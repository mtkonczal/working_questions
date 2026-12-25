"""Stages 2 and 3 of a release. scripts/release.py is stage 1: it builds everything, writes it to public/ on this Mac and saves a state file.

  scripts/release.sh check  [collection]     read-only: numbers, stop rules, question pages quoting old data
  scripts/release.sh finish [collection]     stage 2: check the updated story.md, put it on the page, commit and push
       --approved "WORDS"                    Mike has seen the reasons this release stopped and said to go ahead (quote him)
       --hold "REASON"                       the writer stops the release: a main claim no longer holds, or a new explanation is needed
       --reviewed-unchanged                  every sentence was checked and none needed a change
  scripts/release.sh fallback                20 minutes after stage 1, push the charts alone if the text is still not out (run in the background)
  scripts/release.sh museum <collection>     stage 3: update museum.workingmacro.org's data from the live release

A release stops, and nothing is pushed, for a DATA reason (a failed step or chart, or a headline move larger than 95% of past ones) or a TEXT reason (a
heading changed, a new explanation, a writer's hold). Numbers that do not match the data must be fixed; approval does not skip them. The fallback pushes
charts past a text stop, never past a data stop. Releases that are open at the same time (PCE and GDP) share pages, so they are pushed together.

Exit codes: 0 done; 1 failed; 2 bad arguments; 3 another release step is running; 4 behind origin; 6 text not ready (fix it and rerun); 7 stopped for Mike.
"""
from __future__ import annotations

import argparse
import datetime as dt
import fcntl
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT), str(ROOT / "scripts")]
import yaml  # noqa: E402
import text_check  # noqa: E402

STATES = ROOT / "work" / "release_state"
FALLBACK_MINUTES = 20
MUSEUM = Path(os.environ.get("MUSEUM_RELEASE_DIR", ROOT.parent / "museum-release"))
OPEN = ("charts", "ready")       # built here, not pushed yet


def now() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def key_of(collection: str, period: str, estimate: str | None) -> str:
    return f"{collection}-{period}" + (f"-{estimate}" if estimate else "")


def save(state: dict) -> Path:
    STATES.mkdir(parents=True, exist_ok=True)
    path = STATES / f"{state['key']}.json"; tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2) + "\n"); tmp.replace(path)
    return path


def states(stages=None, collection=None) -> list[dict]:
    """Newest first. A newer release of the same collection replaces an unfinished older one."""
    found = sorted((json.loads(f.read_text()) for f in STATES.glob("*.json")), key=lambda s: s["started"], reverse=True) if STATES.is_dir() else []
    seen, out = set(), []
    for s in found:
        if s["collection"] not in seen: out.append(s)
        seen.add(s["collection"])
    return [s for s in out if (stages is None or s["stage"] in stages) and collection in (None, s["collection"])]


def git(*args, stdin: str | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, input=stdin, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"})


def changed(paths: list[str]) -> list[str]:
    """Every changed or new file under these paths, one path each (renames count as a delete and an add)."""
    out = git("status", "--porcelain", "-z", "-uall", "--no-renames", "--", *paths).stdout
    return sorted(e[3:] for e in out.split("\0") if e)


def open_states() -> list[dict]:
    """Releases built here and not pushed. One whose files were since committed or restored by hand is closed, so it cannot hold up later releases."""
    out = []
    for s in states(OPEN):
        if s["stage"] == "charts" and not s["unpublished"] and not changed([f"content/releases/{s['page']}"]): save({**s, "stage": "closed"})
        else: out.append(s)
    return out


def question_draft(f: str) -> bool:
    parts = f.split("/")
    return parts[:2] == ["content", "questions"] and len(parts) == 4 and parts[3] == "story.md"


def foreign(paths: list[str]) -> list[str]:
    """Changed files here that no open release wrote. Question drafts and site styles are left out: push() never commits those on its own."""
    mine = open_states()
    return [f for f in changed(paths) if not question_draft(f) and not f.startswith("public/site/")
            and not any(f not in s["dirty_before"] and any(f == p or f.startswith(p + "/") for p in s["paths"]) for s in mine)]


# ---- question pages --------------------------------------------------------------------------------------------------------------
def questions(collections: set) -> dict:
    """Question pages charting these collections: {slug: {story, clean, page}}. clean: no unpublished edits in the working story."""
    from editor import editions, registry
    out = {}
    for p in registry.load()[0].values():
        if not editions.is_question(p) or not collections & set(p.collections): continue
        snaps = editions.snapshots(editions.editions_dir(p))
        if snaps:
            last = editions.editions_dir(p) / snaps[-1]
            out[editions.question_slug(p)] = {"page": p.id, "story": p.story, "clean": (last / "story.md").read_text() == p.story_path.read_text(), "latest": str(last.relative_to(ROOT))}
    return out


def old_question_numbers(state: dict) -> dict:
    """{slug: [record]}: numbers in a question's text that match last period's data rather than the newest. A prompt to the writer, not a stop."""
    out = {}
    for slug, q in questions(set(state["collections"])).items():
        charts = {}
        for b in sorted((ROOT / q["latest"] / "build").iterdir()):
            charts.update(text_check.load_charts(b))
        bad = [r for r in text_check.check_numbers((ROOT / q["story"]).read_text(), charts) if r["status"] == "STALE"]
        if bad: out[slug] = bad
    return out


# ---- checks ----------------------------------------------------------------------------------------------------------------------
def review(state: dict) -> dict:
    """{numbers: blocking, data: stops, text: stops, all: every number record} for one release."""
    from editor import registry, service
    page = registry.load()[0][state["page"]]
    text = service.read_story(page)
    charts = text_check.load_charts(ROOT / "collections" / state["build_collection"] / "work" / "builds" / state["build_id"])
    data = list(state["data_warnings"])
    for h in state["headlines"]:
        if h.get("error"): data.append(f"{h['label']}: {h['error']}")
        elif h["large"]: data.append(f"{h['label']} moved {h['move']:+.2f}, from {h['previous']:.2f} to {h['latest']:.2f}. 95% of past moves were within {h['limit']:.2f}")
    if not service.has_prose(text):
        return {"numbers": [], "data": data, "text": [], "all": [], "prose": False}
    recs = text_check.check_numbers(text, charts, text_check.read_sources(page.story_path.parent / "number-sources.yml"), state["before"], page.frequency == "quarterly")
    stops = text_check.text_stops(text, state["before"])
    if state.get("hold"): stops.insert(0, "Held by the writer: " + state["hold"])
    return {"numbers": [r for r in recs if r["status"] in ("STALE", "UNKNOWN")], "data": data, "text": stops, "all": recs, "prose": True}


def unapproved(state: dict, reasons: list[str]) -> list[str]:
    """Approval covers the reasons Mike was shown. A reason that appears later stops the release again."""
    return [x for x in reasons if x not in (state.get("approved") or {}).get("reasons", [])]


def show(state: dict, r: dict, full: bool = False) -> None:
    print(f"\n{state['key']}  build {state['build_id']}")
    for rec in r["all"] if full else r["numbers"]:
        print(f"  {rec['status']:8} {rec['number']:>14}  {rec['why']}\n           {rec['sentence'][:200]}")
    if r["prose"]: print(f"  Numbers: {len(r['all']) - len(r['numbers'])} of {len(r['all'])} match")
    else: print("  This page has no writeup; its charts go out alone.")
    for k in ("data", "text"):
        for reason in r[k]: print(f"  {'STOP' if unapproved(state, [reason]) else 'Approved'} ({k}): {reason}")


def cmd_check(a) -> int:
    todo = states(OPEN + ("charts-live",), a.collection)
    if not todo: print("No release is waiting for its text."); return 0
    rc = 0
    for s in todo:
        r = review(s); show(s, r, full=True)
        for slug, bad in old_question_numbers(s).items():
            print(f"  Question page {slug} still quotes old data ({'edit its story.md' if s['questions'].get(slug, {}).get('clean') else 'its draft had unpublished edits: ask Mike'}):")
            for b in bad: print(f"    {b['number']}  ({b['why']})  {b['sentence'][:160]}")
        rc = max(rc, 6 if r["numbers"] else 7 if unapproved(s, r["data"] + r["text"]) else 0)
    return rc


# ---- push ------------------------------------------------------------------------------------------------------------------------
def behind() -> int | None:
    branch = git("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    if git("fetch", "--quiet", "origin", branch).returncode != 0: return None
    n = git("rev-list", "--count", f"HEAD..origin/{branch}").stdout.strip()
    return int(n) if n.isdigit() else None


def push(batch: list[dict], what: str) -> int:
    """Commit only what these releases wrote, then push. Files that were already changed before the release began, and question drafts nobody published, stay out."""
    n = behind()
    if n is None: print("STOP: could not reach origin; nothing was committed."); return 1
    if n: print(f"STOP: main is {n} commit(s) behind origin. Nothing was committed. Pull first, then rerun."); return 4
    foreign = sorted({f for s in batch for f in s["dirty_before"]} & set(changed(sorted({p for s in batch for p in s["paths"]}))))
    if foreign:
        print("STOP: these release files had uncommitted changes before the release began, so a commit would sweep them in: " + ", ".join(foreign[:10])); return 1
    text_out = {slug for s in batch for slug in s.get("questions_published", [])}
    files, left = [], []
    for f in changed(sorted({p for s in batch for p in s["paths"]})):
        parts = f.split("/")
        (left if (question_draft(f) and parts[2] not in text_out) or f.startswith("public/site/") else files).append(f)
    if left: print("Left uncommitted (not part of this release): " + ", ".join(left))
    names = ", ".join(s["key"] for s in batch)
    if files:
        spec = "\0".join(files)
        add = git("add", "-A", "--pathspec-from-file=-", "--pathspec-file-nul", stdin=spec)
        cm = git("commit", "-m", f"Release: {names} ({what})", "--pathspec-from-file=-", "--pathspec-file-nul", stdin=spec) if add.returncode == 0 else add
        if cm.returncode != 0: print("STOP: git commit failed: " + (cm.stderr or cm.stdout).strip()); return 1
    branch = git("rev-parse", "--abbrev-ref", "HEAD").stdout.strip()
    ps = git("push", "origin", branch)
    if ps.returncode != 0: print("STOP: committed here, but git push failed: " + ps.stderr.strip()); return 1
    sha = git("rev-parse", "--short", "HEAD").stdout.strip()
    for s in batch:
        s["stage"] = "live" if s["stage"] == "ready" else "charts-live"
        s[s["stage"].replace("-", "_") + "_at"], s["commit"] = now(), sha
        save(s)
    print(f"Pushed {sha}: {names} ({what}). GitHub Pages is deploying workingmacro.org.")
    return 0


def push_open() -> int:
    """Push everything built here, once every open release is ready."""
    batch = open_states()
    waiting = [s["key"] for s in batch if s["stage"] != "ready"]
    if waiting:
        print(f"Ready, not pushed yet: {', '.join(waiting)} shares these pages and still needs its text. The push happens when it finishes, or at its 20-minute fallback.")
        return 0
    return push(batch, "charts and text") if batch else 0


# ---- commands --------------------------------------------------------------------------------------------------------------------
def editor(*args) -> int:
    return subprocess.run([sys.executable, "-m", "editor", *args], cwd=ROOT).returncode


def cmd_finish(a) -> int:
    todo = states(OPEN + ("charts-live",), a.collection)
    if not todo: print("No release is waiting for its text."); return 0
    if len(todo) > 1 and not a.collection: print("Name one: " + ", ".join(s["collection"] for s in todo)); return 2
    s = todo[0]
    if s["stage"] == "ready": return push_open()
    if a.hold: s["hold"] = a.hold; save(s)
    if s["unpublished"]: print("STOP: the charts were not published here: " + s["unpublished"]); return 1
    r = review(s)
    if a.approved: s["approved"] = {"words": a.approved, "at": now(), "reasons": r["data"] + r["text"]}; save(s)
    show(s, r)
    if r["numbers"]:
        print("\nFix these numbers in story.md, or record where they come from in number-sources.yml, then rerun."); return 6
    if unapproved(s, r["data"] + r["text"]):
        s["stopped"] = {"data": r["data"], "text": r["text"], "at": now()}; save(s)
        print("\nSTOPPED for Mike. Show him these reasons. When he says to go ahead: scripts/release.sh finish " + s["collection"] + ' --approved "his words"'); return 7
    if r["prose"] and editor("publish-text", "--page", s["page"], *(["--reviewed-unchanged"] if a.reviewed_unchanged else [])) != 0:
        return 6
    done = []
    for slug, q in questions(set(s["collections"])).items():
        if q["clean"]: continue
        if not s["questions"].get(slug, {}).get("clean"):
            print(f"Question {slug}: its draft had unpublished edits before this release, so its text was left alone."); continue
        if editor("publish-text", "--page", q["page"]) != 0: return 6
        done.append(slug)
    s["questions_published"], s["stage"], s["text_at"] = done, "ready", now(); save(s)
    print(f"On this Mac: public/releases/{s['page']}/index.html")
    return push_open()


def fallback_ready(batch: list[dict]) -> str | None:
    """Why the charts must not go out alone, or None."""
    for s in batch:
        if s["unpublished"]: return f"{s['key']}: {s['unpublished']}"
        data = unapproved(s, review(s)["data"])
        if data: return f"{s['key']} has a data problem: " + "; ".join(data)
    return None


def cmd_fallback(a) -> int:
    """Waits without the lock, so finish can run in the meantime."""
    todo = states(("charts",))
    if not todo: print("Nothing is waiting."); return 0
    key = todo[0]["key"]
    due = dt.datetime.fromisoformat(todo[0]["charts_at"].replace("Z", "+00:00")).timestamp() + 60 * FALLBACK_MINUTES
    print(f"{key}: charts go out alone at {dt.datetime.fromtimestamp(due):%H:%M} if the text is not live by then.", flush=True)
    while time.time() < due:
        time.sleep(min(15, max(0.1, due - time.time())))
        if not any(s["key"] == key and s["stage"] == "charts" for s in states()): print(f"{key}: the text is done; no fallback needed."); return 0
    return with_lock(lambda: _fallback(key), wait=300)


def _fallback(key: str) -> int:
    batch = open_states()
    if not any(s["key"] == key and s["stage"] == "charts" for s in batch): print(f"{key}: the text is done; no fallback needed."); return 0
    why = fallback_ready(batch)
    if why: print("STOPPED for Mike, nothing pushed. " + why); return 7
    return push(batch, "charts" if all(s["stage"] == "charts" for s in batch) else "charts and text")


def cmd_museum(a) -> int:
    if not a.collection: print("museum: name the release, e.g. museum jobs"); return 2
    found = states(None, a.collection)
    if not found or found[0]["stage"] != "live":
        print(f"museum: {a.collection} is not live with its text yet; the museum's chart notes come from it."); return 2
    s = found[0]
    if not (MUSEUM / "scripts/update_release.py").is_file(): print(f"museum: no museum checkout at {MUSEUM}"); return 1
    cmd = ["python3", "scripts/update_release.py", a.collection, "--period", s["reference_month"], *(["--estimate", s["estimate"]] if s["estimate"] else [])]
    cmd += ["--accept-renderer"] if a.accept_renderer else []
    cmd += ["--approve"] if a.approve else []
    rc = subprocess.run(cmd, cwd=MUSEUM).returncode
    s["museum"] = {"exit": rc, "at": now()}; save(s)
    return rc


def with_lock(fn, wait: int = 0) -> int:
    path = ROOT / "work" / "release.lock"; path.parent.mkdir(parents=True, exist_ok=True)
    deadline = time.time() + wait
    with path.open("a") as lock:
        while True:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB); break
            except BlockingIOError:
                if time.time() >= deadline: print("release: another release step is running (work/release.lock)."); return 3
                time.sleep(2)
        return fn()


# ---- called by release.py at the end of stage 1 ----------------------------------------------------------------------------------
def open_state(*, collection, period, estimate, month, frequency, page, build_collection, build_id, run_id, collections, paths, dirty_before, before,
               question_state, data_warnings, unpublished, headlines, started) -> dict:
    for old in states(OPEN + ("charts-live",), collection):      # a re-run: keep comparing with the text and drafts from before the first attempt
        if old["period"] == period: before, question_state = old["before"], {**question_state, **old["questions"]}
    try:
        moves = text_check.headline_moves(headlines, text_check.load_charts(ROOT / "collections" / build_collection / "work" / "builds" / build_id), frequency == "quarterly")
    except (OSError, ValueError, KeyError) as e:
        moves = [{"label": "Headline test", "error": f"could not run: {e}"}]
    s = {"key": key_of(collection, period, estimate), "stage": "charts", "collection": collection, "period": period, "estimate": estimate, "reference_month": month,
         "page": page, "build_collection": build_collection, "build_id": build_id, "run_id": run_id, "collections": sorted(collections), "paths": paths,
         "dirty_before": dirty_before, "before": before, "questions": question_state, "data_warnings": data_warnings, "unpublished": unpublished, "headlines": moves,
         "started": started, "charts_at": now()}
    save(s)
    return s


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="scripts/release.sh", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["check", "finish", "fallback", "museum"])
    ap.add_argument("collection", nargs="?")
    ap.add_argument("--approved", metavar="WORDS"); ap.add_argument("--hold", metavar="REASON"); ap.add_argument("--reviewed-unchanged", action="store_true")
    ap.add_argument("--accept-renderer", action="store_true", help="museum: record a reviewed chart style"); ap.add_argument("--approve", action="store_true", help="museum: Mike approved this room; push now and automatically from here on")
    a = ap.parse_args(argv)
    if a.collection and a.collection not in yaml.safe_load((ROOT / "collections/dependencies.yml").read_text()): print(f"release: unknown collection {a.collection!r}"); return 2
    if a.command == "check": return cmd_check(a)
    if a.command == "finish": return with_lock(lambda: cmd_finish(a), wait=60)
    if a.command == "fallback": return cmd_fallback(a)
    return cmd_museum(a)


if __name__ == "__main__":
    sys.exit(main())
