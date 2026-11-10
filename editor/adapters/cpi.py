"""CPI collection adapter. Mirrors adapters/jobs.py (same BuildRef/BuildError, same resolver contract) over cpi/ paths.

Differences from jobs: a REHEARSAL build is eligible for preview (that is what the rehearsal is for) but is flagged, and the
publish path refuses it. Spec resolution is owned by R (cpi/scripts/resolve.R). No network, no recalculation, no build edits.
"""
import hashlib
import json
import re
import subprocess
import tempfile
from pathlib import Path

from .jobs import BuildError, BuildRef, verify_hashes, _json, _edition_field, BUILD_RE, RUN_RE, MONTH_RE

ROOT = Path(__file__).resolve().parent.parent.parent
CPI = ROOT / "cpi"
HAS_LIBRARY = True
LIBRARY_TITLE = "All CPI graphics"
NAME = "cpi"


def validate_build(build_id: str, root: Path = ROOT) -> BuildRef:
    """Raises BuildError unless the build is intact and its run is complete. Rehearsal builds pass but are flagged (BuildRef.rehearsal)."""
    if not BUILD_RE.match(build_id or ""):
        raise BuildError(f"invalid build id {build_id!r}")
    bdir = root / "cpi/work/builds" / build_id
    mpath = bdir / "manifest.json"
    if not mpath.is_file():
        raise BuildError(f"missing manifest for {build_id}")
    verify_hashes(bdir)
    m = _json(mpath)
    if m.get("build_id") != build_id:
        raise BuildError("manifest build_id does not match its directory")
    if m.get("run_status") != "complete":
        raise BuildError(f"run status is {m.get('run_status')!r}, not complete")
    run_id = m.get("run_id", "")
    if not RUN_RE.match(run_id):
        raise BuildError("invalid run id in manifest")
    rpath = root / "cpi/data/runs" / run_id / "manifest.json"
    if not rpath.is_file():
        raise BuildError(f"run manifest not available locally for {run_id}")
    run = _json(rpath)
    if not MONTH_RE.match(run.get("reference_month") or ""):
        raise BuildError("run has no reference month")
    ref = BuildRef(build_id, run_id, run["reference_month"], m.get("built_at", ""), retrieved_at=run.get("retrieved_utc"))
    ref.rehearsal = bool(m.get("rehearsal"))
    return ref


def _scan(root: Path):
    ok, rejected = [], []
    for d in sorted((root / "cpi/work/builds").glob("build-*")):
        try:
            ok.append(validate_build(d.name, root))
        except BuildError as e:
            rejected.append((d.name, str(e)))
    return ok, rejected


def find_edition(ref: BuildRef, root: Path = ROOT):
    p = root / "cpi/work/editions" / f"cpi-{ref.reference_month}.yml"
    return p if p.is_file() and _edition_field(p, "build_id") == ref.build_id else None


def _spec_hash(root: Path, build_id, chart_id):
    f = root / "cpi/work/builds" / str(build_id) / "charts" / chart_id / "spec.json"
    return hashlib.sha256(f.read_bytes()).hexdigest() if BUILD_RE.match(str(build_id)) and f.is_file() else None


def stage_effective_edition(ref: BuildRef, root: Path = ROOT):
    """Same-month rebuild: stage a COPY of the curated edition for the new build; accepted headlines whose chart spec changed become PROPOSED."""
    import yaml
    cur = root / "cpi/work/editions" / f"cpi-{ref.reference_month}.yml"
    if not cur.is_file():
        return None, []
    ed = yaml.safe_load(cur.read_text()); old = ed.get("build_id"); needs = []
    for item in ed.get("charts") or []:
        if item.get("headline") and item.get("headline_status") == "accepted":
            a, b = _spec_hash(root, old, item["id"]), _spec_hash(root, ref.build_id, item["id"])
            if a is None or a != b:
                item["headline_status"] = "proposed"; item["review_note"] = f"figures changed after rebuild {old} -> {ref.build_id}; re-review"; needs.append(item["id"])
    ed.update(build_id=ref.build_id, run_id=ref.run_id, status="draft", release_id=f"{ed.get('release_id', cur.stem)}-rebuild-{ref.build_id[-4:]}")
    dest = root / ".editor-work" / "editions"; dest.mkdir(parents=True, exist_ok=True)
    out = dest / f"cpi-{ref.build_id}.yml"; out.write_text(yaml.safe_dump(ed, sort_keys=False, allow_unicode=True))
    return out, needs


def resolve_build(root: Path = ROOT, min_reference_month: str | None = None) -> BuildRef:
    """Newest eligible build: reference month, then a NON-rehearsal build over a rehearsal one for the same month, then build time, then id."""
    ok, rejected = _scan(root)
    if not ok:
        raise BuildError("no eligible CPI build found" + (": " + "; ".join(f"{b}: {r}" for b, r in rejected[-3:]) if rejected else ""))
    ref = max(ok, key=lambda r: (r.reference_month, not r.rehearsal, r.built_at, r.build_id))
    if min_reference_month and ref.reference_month < min_reference_month:
        raise BuildError(f"resolved reference month {ref.reference_month} is older than {min_reference_month}")
    ref.notes = []
    if ref.rehearsal:
        ref.notes.append(f"REHEARSAL data for {ref.reference_month}: a practice pull, not a release vintage. It can be previewed but not published.")
    p = find_edition(ref, root)
    if p:
        ref.edition, ref.edition_id = str(p), _edition_field(p, "release_id"); return ref
    try:
        staged, needs = stage_effective_edition(ref, root)
    except Exception as e:
        staged, needs = None, []; ref.notes.append(f"edition could not be staged ({e}); neutral titles in use")
    if staged:
        ref.edition, ref.edition_id = str(staged), _edition_field(staged, "release_id")
        ref.notes.append(f"Rebuild for {ref.reference_month}: the curated edition was applied to build {ref.build_id}." + (f" {len(needs)} headline(s) whose figures changed are marked PROPOSED." if needs else ""))
    return ref


def chart_csv(ref: BuildRef, chart_id: str) -> str:
    return (ROOT / "cpi/work/builds" / ref.build_id / "charts" / chart_id / "data.csv").read_text()


def run_resolver(ref: BuildRef, placements: list, library: bool = False, root: Path = ROOT, *, chartbook: bool = False) -> dict:
    with tempfile.TemporaryDirectory() as td:
        req, out = Path(td) / "req.json", Path(td) / "out.json"
        req.write_text(json.dumps({"build_id": ref.build_id, "edition": ref.edition, "library": library, "chartbook": chartbook, "placements": placements}))
        r = subprocess.run(["Rscript", str(root / "cpi/scripts/resolve.R"), "--request", str(req), "--out", str(out)], capture_output=True, text=True, cwd=root)
        if r.returncode != 0 or not out.exists():
            raise BuildError("resolver failed: " + (r.stderr.strip().splitlines() or ["unknown error"])[-1])
        return _json(out)
