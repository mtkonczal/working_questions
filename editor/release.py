"""Unified monthly release CLI: `python3 -m editor release <collection> <YYYY-MM>` and `python3 -m editor status`.

Wraps the existing per-collection R refresh/build scripts cleanly:
- Loads credentials (BLS_KEY, BLS_CONTACT_EMAIL) from environment, repo `.env`, or `~/.Renviron` (never prints values).
- Captures explicit run-... and build-... IDs from command output (never `ls | sort | tail -1`).
- Runs rollover uniformly and prints one clear end-of-run checklist of next actions (editor, Pass 2, stale questions, Lab).
"""
from __future__ import annotations

import datetime
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MONTH_RE = re.compile(r"^\d{4}-\d{2}$")
RUN_RE = re.compile(r"\b(run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4,})\b")
REV_RE = re.compile(r"\b(revrun-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4,})\b")
BUILD_RE = re.compile(r"\b(build-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4,})\b")

COLLECTIONS = {
    "jobs": {"needs": ["BLS_KEY"], "frequency": "monthly", "lab": "labor-market", "wageprices": False},
    "cpi": {"needs": ["BLS_CONTACT_EMAIL"], "frequency": "monthly", "lab": "inflation-distribution", "wageprices": True},
    "pce": {"needs": [], "frequency": "monthly", "lab": "inflation-distribution", "wageprices": True},
    "jolts": {"needs": ["BLS_KEY"], "frequency": "monthly", "lab": None, "wageprices": False},
    "gdp": {"needs": [], "frequency": "quarterly", "lab": None, "wageprices": False},
    "eci": {"needs": ["BLS_KEY"], "frequency": "quarterly", "lab": None, "wageprices": True},
}


def _parse_env_file(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    try:
        if not path.is_file():
            return out
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return out
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip().strip('"').strip("'")
        if k and v:
            out[k] = v
    return out


def load_env(root: Path = ROOT) -> dict[str, str]:
    """Merge `~/.Renviron`, `<repo>/.env`, and current os.environ (os.environ wins)."""
    env = {}
    env.update(_parse_env_file(Path.home() / ".Renviron"))
    env.update(_parse_env_file(root / ".env"))
    env.update(os.environ)
    return env


def _run_step(name: str, cmd: list[str], env: dict[str, str], log_path: Path, dry_run: bool = False) -> tuple[int, str]:
    print(f"\n== {name} ==")
    if dry_run:
        print("  [dry-run]", " ".join(cmd))
        return 0, ""
    t0 = datetime.datetime.now(datetime.timezone.utc)
    proc = subprocess.Popen(cmd, cwd=str(ROOT), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines: list[str] = []
    assert proc.stdout is not None
    with log_path.open("a", encoding="utf-8") as log:
        log.write(f"\n== {name} ==\n")
        for line in proc.stdout:
            if "built under R" in line or line.startswith("Warning message"):
                continue
            sys.stdout.write(line)
            log.write(line)
            lines.append(line)
        rc = proc.wait()
        dt = int((datetime.datetime.now(datetime.timezone.utc) - t0).total_seconds())
        footer = f"== {name}: {dt}s (exit {rc})\n"
        sys.stdout.write(footer)
        log.write(footer)
    return rc, "".join(lines)


def run_release(
    collection: str,
    reference_month: str,
    *,
    estimate: str | None = None,
    release_date: str | None = None,
    rehearsal: bool = False,
    skip_preview: bool = False,
    dry_run: bool = False,
) -> int:
    if collection not in COLLECTIONS:
        print(f"release: unknown collection {collection!r}; choose from: {', '.join(COLLECTIONS)}", file=sys.stderr)
        return 2
    if not MONTH_RE.match(reference_month):
        print(f"release: reference month must be YYYY-MM, not {reference_month!r}", file=sys.stderr)
        return 2
    if collection == "gdp" and estimate not in ("advance", "second", "third"):
        print("release: GDP requires --estimate advance|second|third", file=sys.stderr)
        return 2

    cfg = COLLECTIONS[collection]
    env = load_env()
    missing = [k for k in cfg["needs"] if not env.get(k)]
    if missing:
        print(f"release: missing required credential(s) {', '.join(missing)} (set in environment, .env, or ~/.Renviron).", file=sys.stderr)
        return 2

    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    log_dir = ROOT / "collections" / collection / "work" / "release_logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    log_path = log_dir / f"{collection}-{reference_month}-{stamp}.log"

    # 1. Refresh
    refresh_cmd = ["Rscript", f"collections/{collection}/scripts/refresh.R", "--reference-month", reference_month]
    if collection == "gdp" and estimate:
        refresh_cmd += ["--estimate", estimate]
    if collection == "jobs" and release_date:
        refresh_cmd += ["--release-date", release_date]
    if rehearsal:
        refresh_cmd += ["--rehearsal"]

    rc, out = _run_step("1. Refresh data", refresh_cmd, env, log_path, dry_run=dry_run)
    if rc != 0:
        print("STOP: refresh failed; previous snapshot is untouched.", file=sys.stderr)
        return rc
    runs = RUN_RE.findall(out)
    run_id = runs[-1] if runs else ("run-DRYRUN" if dry_run else "")
    if not run_id:
        print(f"STOP: refresh did not report a run ID. See {log_path}", file=sys.stderr)
        return 1

    # 1b. Jobs revisions scrape (non-fatal)
    aux_args: list[str] = []
    if collection == "jobs":
        rev_cmd = ["Rscript", "collections/jobs/scripts/refresh_revisions.R", "--reference-month", reference_month]
        r_rc, r_out = _run_step("1b. Fetch CES revisions", rev_cmd, env, log_path, dry_run=dry_run)
        revs = REV_RE.findall(r_out)
        if r_rc == 0 and revs:
            aux_args = ["--aux-run", revs[-1]]
        elif not dry_run:
            print("NOTE: revisions scrape incomplete; revisions chart will show PENDING.")

    # 2. Offline build
    build_cmd = ["Rscript", f"collections/{collection}/scripts/build.R", "--run-id", run_id, *aux_args]
    rc, b_out = _run_step("2. Build charts (offline)", build_cmd, env, log_path, dry_run=dry_run)
    if rc != 0:
        print(f"STOP: build failed. See {log_path}", file=sys.stderr)
        return rc
    builds = BUILD_RE.findall(b_out)
    build_id = builds[-1] if builds else ("build-DRYRUN" if dry_run else "")
    if not build_id:
        print(f"STOP: build did not report a build ID. See {log_path}", file=sys.stderr)
        return 1

    if not dry_run:
        latest_txt = ROOT / "collections" / collection / "work" / "latest.txt"
        extra = f" estimate={estimate}" if estimate else ""
        latest_txt.write_text(f"run={run_id} build={build_id} ref={reference_month}{extra}\n", encoding="utf-8")

    # 3. Pointer (jobs) & rollover
    if not rehearsal:
        if collection == "jobs":
            if "status: complete" in out or dry_run:
                _run_step("3a. Register Jobs pointer", [sys.executable, "-m", "editor", "pointer", "--build", build_id], env, log_path, dry_run=dry_run)
        _run_step("3. Rollover story", [sys.executable, "-m", "editor", "rollover", "--page", collection], env, log_path, dry_run=dry_run)

    # 3b. No draft step: publish the validated build (briefing as charts only on a new month, All graphics, homepage date).
    #     Jobs publishes only from a complete run (a partial API run is never released).
    if not rehearsal and (collection != "jobs" or "status: complete" in out or dry_run):
        _run_step("3b. Publish graphics", [sys.executable, "-m", "editor", "publish-graphics", "--page", collection], env, log_path, dry_run=dry_run)
    # 4. Preview
    if not skip_preview:
        prev_sh = ROOT / "collections" / collection / "scripts" / "preview.sh"
        prev_r = ROOT / "collections" / collection / "scripts" / "preview.R"
        if prev_sh.is_file():
            _run_step("4. Assemble preview", [str(prev_sh)], env, log_path, dry_run=dry_run)
        elif prev_r.is_file():
            _run_step("4. Assemble preview", ["Rscript", str(prev_r), "--build-id", build_id], env, log_path, dry_run=dry_run)

    # 5. Downstream non-rehearsal hooks
    lab_updated = False
    lab_failed = False
    if not rehearsal and cfg["lab"]:
        lab_cmd = ["Rscript", f"content/lab/{cfg['lab']}/scripts/update.R", "--collection", collection, "--run-id", run_id]
        lrc, _ = _run_step(f"5a. Update {cfg['lab']} artifact", lab_cmd, env, log_path, dry_run=dry_run)
        if lrc == 0:
            lab_updated = True
            # No draft step: a refreshed Lab piece is published at once.
            _run_step(f"5a'. Publish {cfg['lab']}", [sys.executable, "-m", "editor", "lab", "publish", cfg["lab"]], env, log_path, dry_run=dry_run)
        else:
            lab_failed = True
            print(f"WARNING: collection build succeeded, but {cfg['lab']} update failed (exit {lrc}).")
    if not rehearsal and cfg["wageprices"]:
        _run_step("5b. Refresh wage-price question", [sys.executable, "collections/wageprices/scripts/build.py", "--refresh"], env, log_path, dry_run=dry_run)

    # 6. End-of-run checklist
    print("\n================ NEXT STEPS ================")
    print(f"Collection: {collection} ({reference_month})  |  Run: {run_id}  |  Build: {build_id}")
    print(f"Log:        {log_path.relative_to(ROOT)}")
    print(f"1. Graphics are live. Write the briefing text, then publish: python3 -m editor --open {collection}")
    if collection == "jobs":
        print(f"2. Run Pass 2 (flat files):    collections/jobs/scripts/release_flatfiles.sh {reference_month}")
    if lab_updated and cfg["lab"]:
        print(f"   Interactive {cfg['lab']}: updated and published")
    if not dry_run:
        from . import registry, service
        pages, _ = registry.load()
        stale = service.stale_questions(pages)
        if stale:
            print(f"   Refresh {len(stale)} stale question(s): python3 -m editor questions refresh --all-stale")
            for slug in stale:
                print(f"     - {slug}")
        else:
            print("   Questions: all up to date.")
    print("============================================")
    return 1 if lab_failed else 0


def print_status() -> int:
    from . import registry, service
    env = load_env()
    pages, _ = registry.load()
    rel_idx_path = ROOT / "public" / "releases" / "index.json"
    rel_idx = json.loads(rel_idx_path.read_text()) if rel_idx_path.is_file() else {"collections": {}}
    colls = rel_idx.get("collections", {})

    print("Working Questions — Release Status")
    print("Credentials:", ", ".join(f"{k}={'set' if env.get(k) else 'MISSING'}" for k in ("BLS_KEY", "BLS_CONTACT_EMAIL")))
    print()
    print(f"{'Collection':12} {'Published':12} {'Local latest':14} {'Needs':20}")
    print("-" * 62)
    for name, cfg in COLLECTIONS.items():
        pub = (colls.get(name) or {}).get("latest") or "none"
        latest_file = ROOT / "collections" / name / "work" / "latest.txt"
        loc = "-"
        if latest_file.is_file():
            m = re.search(r"(?:ref|reference_month)=(\d{4}-\d{2})", latest_file.read_text())
            if m:
                loc = m.group(1)
        needs = ", ".join(cfg["needs"]) or "(public)"
        print(f"{name:12} {pub:12} {loc:14} {needs:20}")

    stale = service.stale_questions(pages)
    print()
    if stale:
        print(f"Stale questions ({len(stale)}): {', '.join(stale)}")
        print("  Run: python3 -m editor questions refresh --all-stale")
    else:
        print("Questions: all published questions match their newest local builds.")
    return 0
