"""Jobs collection adapter: build selection, edition lookup, chart list and effective specs.

Reads saved artifacts only. Spec resolution (headline and window) is owned by R (collections/jobs/scripts/resolve.R, collections/jobs/R/story.R);
this module resolves WHICH build to use and calls R in batch. No network, no recalculation, no build modification.
"""
import hashlib
import json
import re
import subprocess
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
JOBS = ROOT / "jobs"
BUILD_RE = re.compile(r"^build-\d{8}T\d{6}Z-[0-9a-f]{4}$")
RUN_RE = re.compile(r"^run-\d{8}T\d{6}Z-[0-9a-f]{4}$")
MONTH_RE = re.compile(r"^\d{4}-\d{2}$")


HAS_LIBRARY = True   # this collection can list every registered chart for the library page


class BuildError(Exception):
    pass


@dataclass
class BuildRef:
    build_id: str
    run_id: str
    reference_month: str
    built_at: str
    edition: str | None = None          # absolute path to the edition used (curated or effective), or None => neutral titles
    edition_id: str | None = None
    source: str = "scan"                # "pointer" | "scan"
    notes: list = field(default_factory=list)

    retrieved_at: str | None = None

    def public(self):
        return {k: v for k, v in self.__dict__.items() if k != "edition"}


def _json(p: Path):
    return json.loads(p.read_text())


def verify_hashes(bdir: Path) -> None:
    """Every file listed in SHA256SUMS must exist and match."""
    sums = bdir / "SHA256SUMS"
    if not sums.exists():
        raise BuildError("missing SHA256SUMS")
    for line in sums.read_text().splitlines():
        if not line.strip():
            continue
        digest, _, name = line.strip().partition(" ")   # R writes "<sha256> <relative path>"
        name = name.strip().lstrip("*")
        f = (bdir / name).resolve()
        if bdir.resolve() not in f.parents or not f.is_file():
            raise BuildError(f"hash entry points outside the build or is missing: {name}")
        if hashlib.sha256(f.read_bytes()).hexdigest() != digest.strip():
            raise BuildError(f"hash mismatch: {name}")


def validate_build(build_id: str, root: Path = ROOT) -> BuildRef:
    """Raises BuildError unless the build is an eligible, complete, non-rehearsal release build. IDs resolve under THIS repo."""
    if not BUILD_RE.match(build_id or ""):
        raise BuildError(f"invalid build id {build_id!r}")
    bdir = root / "collections/jobs/work/builds" / build_id
    mpath = bdir / "manifest.json"
    if not mpath.is_file():
        raise BuildError(f"missing manifest for {build_id}")
    verify_hashes(bdir)
    m = _json(mpath)
    if m.get("build_id") != build_id:
        raise BuildError("manifest build_id does not match its directory")
    if m.get("run_status") != "complete":
        raise BuildError(f"run status is {m.get('run_status')!r}, not complete")
    if "REHEARSAL" in (m.get("run_note") or ""):
        raise BuildError("rehearsal build")
    run_id = m.get("run_id", "")
    if not RUN_RE.match(run_id):
        raise BuildError("invalid run id in manifest")
    rpath = root / "collections/jobs/data/runs" / run_id / "manifest.json"
    if not rpath.is_file():
        raise BuildError(f"run manifest not available locally for {run_id}")
    run = _json(rpath)
    if not MONTH_RE.match(run.get("reference_month") or ""):
        raise BuildError("run has no reference month")
    if run.get("status") != "complete":
        raise BuildError("data run did not complete")
    return BuildRef(build_id, run_id, run["reference_month"], m.get("built_at", ""), retrieved_at=run.get("finished_at"))


def _scan(root: Path):
    ok, rejected = [], []
    for d in sorted((root / "collections/jobs/work/builds").glob("build-*")):
        try:
            ok.append(validate_build(d.name, root))
        except BuildError as e:
            rejected.append((d.name, str(e)))
    return ok, rejected


def _edition_field(path: Path, key: str):
    for line in path.read_text().splitlines():
        if line.startswith(key + ":"):
            return line.split(":", 1)[1].strip().strip("'\"")
    return None


def find_edition(ref: BuildRef, root: Path = ROOT):
    """Curated edition for this release: jobs-<reference month>.yml, valid only if it references THIS build.
    Otherwise None (neutral titles); an effective edition for same-month rebuilds is staged by the editor, never overwritten here."""
    p = root / "collections/jobs/work/editions" / f"jobs-{ref.reference_month}.yml"
    if p.is_file() and _edition_field(p, "build_id") == ref.build_id:
        return p
    return None


def _spec_hash(root: Path, build_id, chart_id):
    f = root / "collections/jobs/work/builds" / str(build_id) / "charts" / chart_id / "spec.json"
    return hashlib.sha256(f.read_bytes()).hexdigest() if BUILD_RE.match(str(build_id)) and f.is_file() else None


def stage_effective_edition(ref: BuildRef, root: Path = ROOT):
    """Same-month rebuild: the curated edition references an older build, so it cannot be used as is (its ID check stays intact).
    Stage a COPY for the new build under .editor-work/editions/. Accepted headlines whose chart spec changed (or whose old build
    is gone) are demoted to 'proposed' so they show as needing review. The curated edition is never modified."""
    import yaml
    cur = root / "collections/jobs/work/editions" / f"jobs-{ref.reference_month}.yml"
    if not cur.is_file():
        return None, []
    ed = yaml.safe_load(cur.read_text())
    old = ed.get("build_id"); needs = []
    for item in ed.get("charts") or []:
        if item.get("headline") and item.get("headline_status") == "accepted":
            a, b = _spec_hash(root, old, item["id"]), _spec_hash(root, ref.build_id, item["id"])
            if a is None or a != b:
                item["headline_status"] = "proposed"; item["review_note"] = f"figures changed after rebuild {old} -> {ref.build_id}; re-review"; needs.append(item["id"])
    ed.update(build_id=ref.build_id, run_id=ref.run_id, status="draft", release_id=f"{ed.get('release_id', cur.stem)}-rebuild-{ref.build_id[-4:]}")
    dest = root / ".editor-work" / "editions"; dest.mkdir(parents=True, exist_ok=True)
    out = dest / f"{ref.build_id}.yml"; out.write_text(yaml.safe_dump(ed, sort_keys=False, allow_unicode=True))
    return out, needs


def resolve_build(root: Path = ROOT, min_reference_month: str | None = None) -> BuildRef:
    """Validated pointer collections/jobs/work/released.json first; otherwise scan. Newest reference month, then build time, then id.
    Never accepts a regression below min_reference_month."""
    notes, ref = [], None
    ptr = root / "collections/jobs/work/released.json"
    if ptr.is_file():
        try:
            data = _json(ptr)
            ref = validate_build(data["build"], root)
            if ref.run_id != data.get("run") or ref.reference_month != data.get("reference_month"):
                raise BuildError("pointer disagrees with manifests")
            ref.source = "pointer"
        except (BuildError, KeyError, ValueError) as e:
            notes.append(f"released.json rejected ({e}); scanned builds instead")
            ref = None
    if ref is None:
        ok, rejected = _scan(root)
        if not ok:
            raise BuildError("no eligible build found" + (": " + "; ".join(f"{b}: {r}" for b, r in rejected[-3:]) if rejected else ""))
        ref = max(ok, key=lambda r: (r.reference_month, r.built_at, r.build_id))
    if min_reference_month and ref.reference_month < min_reference_month:
        raise BuildError(f"resolved reference month {ref.reference_month} is older than {min_reference_month}")
    ref.notes = notes
    p = find_edition(ref, root)
    if p:
        ref.edition, ref.edition_id = str(p), _edition_field(p, "release_id")
        return ref
    try:
        staged, needs = stage_effective_edition(ref, root)
    except Exception as e:                        # a bad edition must not block writing; fall back to neutral titles
        staged, needs = None, []; ref.notes.append(f"edition could not be staged ({e}); neutral titles in use")
    if staged:
        ref.edition, ref.edition_id = str(staged), _edition_field(staged, "release_id")
        ref.notes.append(f"Rebuild for {ref.reference_month}: the curated edition was applied to build {ref.build_id}."
                         + (f" {len(needs)} headline(s) whose figures changed are marked PROPOSED and need review." if needs else " No reviewed headline's figures changed."))
    else:
        ref.notes.append(f"No reviewed headlines exist for {ref.reference_month}. Charts use neutral titles; earlier months' headlines are not carried forward.")
    return ref


def write_pointer(build_id: str, root: Path = ROOT) -> dict:
    """Called by release.sh after a successful full release. Refuses anything that is not eligible."""
    ref = validate_build(build_id, root)
    data = {"build": ref.build_id, "run": ref.run_id, "reference_month": ref.reference_month,
            "manifest_sha256": hashlib.sha256((root / "collections/jobs/work/builds" / build_id / "manifest.json").read_bytes()).hexdigest(),
            "written_at": ref.built_at}
    tmp = root / "collections/jobs/work/released.json.tmp"
    tmp.write_text(json.dumps(data, indent=2) + "\n")
    tmp.replace(root / "collections/jobs/work/released.json")
    return data


def chart_csv(ref: BuildRef, chart_id: str) -> str:
    return (ROOT / "collections/jobs/work/builds" / ref.build_id / "charts" / chart_id / "data.csv").read_text()


def run_resolver(ref: BuildRef, placements: list, library: bool = False, root: Path = ROOT, *, chartbook: bool = False) -> dict:
    """placements: [{"occurrence","chart_id","window"}]. One batch call to R."""
    with tempfile.TemporaryDirectory() as td:
        req, out = Path(td) / "req.json", Path(td) / "out.json"
        req.write_text(json.dumps({"build_id": ref.build_id, "edition": ref.edition, "library": library, "chartbook": chartbook, "placements": placements}))
        r = subprocess.run(["Rscript", str(root / "collections/jobs/scripts/resolve.R"), "--request", str(req), "--out", str(out)],
                           capture_output=True, text=True, cwd=root)
        if r.returncode != 0 or not out.exists():
            raise BuildError("resolver failed: " + (r.stderr.strip().splitlines() or ["unknown error"])[-1])
        return _json(out)
