"""Orchestration: story text + registry + collection adapters -> reader files. Shared by the CLI and the (step 4) web service."""
import hashlib
import importlib
import json
import os
import re
import shutil
from pathlib import Path

from . import assemble, registry
from .adapters.base import BuildError, CollectionAdapter
from .story import Chart, directive_text, parse

ROOT = registry.ROOT


def build_adapters(collections: dict) -> dict:
    """One adapter per collection in editor/pages.yml. An entry with an `adapter:` key loads editor/adapters/<key>.py (a subclass with
    that collection's special rules); an entry without one gets the plain CollectionAdapter. That is the path a new release takes."""
    out = {}
    for name, spec in collections.items():
        key = (spec or {}).get("adapter")
        out[name] = importlib.import_module(f".adapters.{key}", __package__).ADAPTER if key else CollectionAdapter(name)
    return out


ADAPTERS = build_adapters(registry.load()[1])


def read_story(page) -> str:
    return page.story_path.read_text() if page.story_path.exists() else ""


def read_png_titles(page):
    path = page.story_path.with_name("png-titles.json")
    return json.loads(path.read_text()) if path.exists() else {}


def resolve_page(page, text: str, refs: dict | None = None, min_reference_month: str | None = None) -> dict:
    """Parse the story and resolve every placement against its collection's selected build. No files written."""
    parsed = parse(text)
    result = {"parsed": parsed, "meta": None, "resolved": {}, "errors": [], "builds": {}}
    for coll in page.collections:
        adapter = ADAPTERS[coll]
        mine = [c for c in parsed.charts if c.collection == coll]
        try:
            ref = (refs or {}).get(coll) or adapter.resolve_build(ROOT, min_reference_month)
            out = adapter.run_resolver(ref, [{"occurrence": c.occurrence, "chart_id": c.chart_id, "window": c.window} for c in mine])
        except BuildError as e:
            result["errors"].append(f"{coll}: {e}")
            for c in mine:
                result["resolved"][c.occurrence] = {"status": "unavailable", "reason": f"No eligible {coll} build: {e}"}
            continue
        result["builds"][coll] = ref
        result["resolved"].update(out["results"])
        result.setdefault("sources", []).append({"collection": coll, "reference_month": ref.reference_month, "build_id": ref.build_id, "run_id": ref.run_id})
        result["meta"] = result["meta"] or {"reference_month": ref.reference_month, "build_id": ref.build_id, "run_id": ref.run_id,
                                            "edition_id": out.get("edition_id"), "edition_status": out.get("edition_status"), "built_at": ref.built_at, "retrieved_at": ref.retrieved_at}
        if getattr(ref, "rehearsal", False): result["meta"]["rehearsal"] = True
    for c in parsed.charts:
        if c.collection not in page.collections:
            result["resolved"][c.occurrence] = {"status": "unknown", "reason": f"Collection '{c.collection}' is not allowed on page '{page.id}'."}
            parsed.diagnostics.append({"line": c.line, "level": "error", "message": f"collection '{c.collection}' not allowed on this page"})
    return result


def render_files(page, text: str, out_dir: Path, mode: str = "draft", refs: dict | None = None, published_at: str | None = None, png_titles=None, editor_preview=False, prior_publication=None) -> dict:
    """Write index.html, library.html and versioned assets into out_dir (created if needed). Returns a summary."""
    if png_titles is None:
        png_titles = read_png_titles(page)
    r = resolve_page(page, text, refs)
    if r["meta"] is None:
        raise BuildError("; ".join(r["errors"]) or "no data build available")
    prior = prior_publication if prior_publication is not None else (_read_json(page.out_dir / "status.json") or {})
    same_month = prior.get("reference_month") == r["meta"]["reference_month"]
    first = (prior.get("first_published_at") or prior.get("published_at")) if same_month else None
    r["meta"]["first_published_at"] = first or published_at
    r["meta"]["published_at"] = published_at or (prior.get("published_at") if same_month else None)
    r["meta"]["sources"] = r.get("sources", [])           # every collection's period is displayed, not just the first
    out_dir.mkdir(parents=True, exist_ok=True)
    ver = assemble.copy_assets(out_dir)
    home = assemble.relhome(page.out_dir if mode == "published" else out_dir)
    index = None
    # Library: neutral titles for every registered chart of the first collection that offers one (none => no library page).
    lib_coll = next((c for c in page.collections if getattr(ADAPTERS[c], "HAS_LIBRARY", False) and c in r["builds"]), None)
    pairs = [("index.html", index)]
    if lib_coll:
        ref = r["builds"][lib_coll]
        body = ADAPTERS[lib_coll].run_resolver(ref, [], root=ROOT, chartbook=True)["chartbook"]
        library = assemble.build_library(ref.public(), body, mode=mode, home_href=home, ver=ver, title=page.library_title, png_titles=png_titles, editor_page=page.id if editor_preview else None, rehearsal=bool(r["meta"].get("rehearsal")))
        pairs.insert(0, ("library.html", library))
    # Bundle the frozen build CSV so reader downloads also work on local file URLs.
    for placement in r["parsed"].charts:
        chart = r["resolved"].get(placement.occurrence, {})
        read_csv = getattr(ADAPTERS.get(placement.collection), "chart_csv", None)
        if read_csv and chart.get("status") == "built":
            chart["spec"]["csv"] = read_csv(r["builds"][placement.collection], placement.chart_id)
    index = assemble.build_briefing(page, r["parsed"], r["meta"], r["resolved"], mode=mode, home_href=home, ver=ver, library_href="library.html" if lib_coll else None, library_label=page.library_title, png_titles=png_titles)
    pairs[-1] = ("index.html", index)
    for name, content in pairs:   # entry file last: it is the commit point
        tmp = out_dir / f".{name}.tmp"
        tmp.write_text(content); os.replace(tmp, out_dir / name)
    return {"out": str(out_dir), "meta": r["meta"], "diagnostics": r["parsed"].diagnostics, "assets": ver,
            "charts": len(r["parsed"].charts), "errors": r["errors"]}


def seed_story(page, edition_path: Path) -> str:
    """One-time seed from the curated edition: chart order only (assessment/findings are empty in Oct). Refuses to overwrite."""
    import yaml
    if page.story_path.exists():
        raise FileExistsError(f"{page.story} already exists; seeding never overwrites an existing story")
    ed = yaml.safe_load(edition_path.read_text())
    parts = []
    if (ed.get("assessment") or "").strip():
        parts.append(ed["assessment"].strip())
    if ed.get("findings"):
        parts.append("\n".join("- " + f for f in ed["findings"]))
    parts += [directive_text(page.collections[0], c["id"]) for c in ed["charts"]]
    text = "\n\n".join(parts) + "\n"
    page.story_path.parent.mkdir(parents=True, exist_ok=True)
    page.story_path.write_text(text)
    return text


def story_edition_path(page) -> Path:
    return page.story_path.with_name("edition.json")


def _read_json(p: Path):
    try: return json.loads(p.read_text())
    except Exception: return None


def rollover_story(page, ref, default_ids: list | None = None) -> dict:
    """Editorial rollover for a page that follows a monthly release (CPI).

    Same reference month as the story's edition marker: nothing changes (in-progress prose survives every rebuild of that edition).
    New month: archive the story, then write a fresh one that keeps the previous section order, chart IDs and windows
    (chart directives and Markdown headings) with ALL other prose blank. First time with no story: seed from default_ids.
    Never overwrites an archive. A rehearsal build rolls over like any other, so the rehearsal story is archived, not lost."""
    marker = story_edition_path(page); cur = _read_json(marker)
    coll = page.collections[0]
    def write_marker(rolled_from):
        rec = {"reference_month": ref.reference_month, "build_id": ref.build_id, "rehearsal": bool(getattr(ref, "rehearsal", False)), "rolled_from": rolled_from,
               "rolled_at": __import__("datetime").datetime.now(__import__("datetime").timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
        page.story_path.parent.mkdir(parents=True, exist_ok=True); marker.write_text(json.dumps(rec, indent=2) + "\n"); return rec
    if cur and cur.get("reference_month") == ref.reference_month and page.story_path.exists():
        return {"action": "preserved", "reference_month": ref.reference_month}
    if not page.story_path.exists():
        ids = default_ids or []
        page.story_path.parent.mkdir(parents=True, exist_ok=True)
        page.story_path.write_text("\n\n".join(directive_text(coll, i) for i in ids) + ("\n" if ids else ""))
        write_marker(None); return {"action": "seeded", "charts": len(ids), "reference_month": ref.reference_month}
    old = page.story_path.read_text(); parsed = parse(old)
    tag = (cur or {}).get("reference_month") or "unknown"
    arch = page.story_path.parent / "archive"; arch.mkdir(exist_ok=True)
    dest = arch / f"story-{tag}.md"; n = 2
    while dest.exists(): dest = arch / f"story-{tag}-{n}.md"; n += 1
    dest.write_text(old)
    parts = []
    for b in parsed.blocks:
        if isinstance(b, Chart): parts.append(directive_text(b.collection, b.chart_id, b.window, b.show_title))
        else:
            heads = [ln for ln in b.text.split("\n") if ln.startswith("#")]
            if heads: parts.append("\n".join(heads))
    page.story_path.write_text("\n\n".join(parts) + ("\n" if parts else ""))
    write_marker(tag); return {"action": "rolled", "archived_to": str(dest.relative_to(page.root)), "charts": len(parsed.charts), "reference_month": ref.reference_month, "rolled_from": tag}


def _atomic_copy(src: Path, dst: Path):
    tmp = dst.with_name(f".{dst.name}.tmp"); shutil.copyfile(src, tmp); os.replace(tmp, dst)


def validate_candidate(stage: Path, expect_charts: int):
    """A complete candidate must have both pages, its asset directory, parseable specs and one mount per built chart."""
    idx = (stage / "index.html").read_text()
    m = re.search(r'<script id="specs" type="application/json">(.*?)</script>', idx, re.S)
    if not m: raise ValueError("candidate has no spec block")
    specs = json.loads(m.group(1).replace("<\\/", "</"))
    mounts = len(re.findall(r'class="mount" data-occ="', idx))
    if mounts != len(specs): raise ValueError(f"{mounts} mounts but {len(specs)} specs")
    ver = re.search(r'assets/([0-9a-f]{10})/theme.css', idx).group(1)
    for n in ("working-questions.svg", "theme.css", "style.css", "renderer.js", "d3-7.9.0.min.js", "plot-0.6.16.umd.min.js"):
        if not (stage / "assets" / ver / n).is_file(): raise ValueError(f"missing asset {n}")
    if 'href="library.html"' in idx and not (stage / "library.html").is_file(): raise ValueError("missing library.html")
    return ver


def publish(page, text: str, refs: dict, story_revision: str, stage_root: Path, out_dir: Path | None = None, _fail_before_entry: bool = False, png_titles=None) -> dict:
    """Stage a complete published-mode candidate, validate it, then activate. Commit point = atomic replace of index.html.
    Assets are immutable (assets/<hash>/) and added first, so a failure at any earlier step leaves the previous page and its
    assets untouched. status.json (read by the homepage and calendar) is written after the commit."""
    import datetime, secrets
    out_dir = out_dir or page.out_dir
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for coll, ref in (refs or {}).items():       # a rehearsal pull is practice data: previewable, never publishable
        if getattr(ref, "preview_only", False):
            raise BuildError(f"{coll} build {ref.build_id} is DRAFT ONLY; validation review is required before publication")
        if getattr(ref, "rehearsal", False):
            raise BuildError(f"{coll} build {ref.build_id} is a REHEARSAL build and cannot be published")
    stage = stage_root / secrets.token_hex(6)
    try:
        prior = _read_json(out_dir / "status.json") or {}
        s = render_files(page, text, stage, mode="published", refs=refs, published_at=now, png_titles=png_titles, prior_publication=prior)
        ver = validate_candidate(stage, s["charts"])
        out_dir.mkdir(parents=True, exist_ok=True); (out_dir / "assets").mkdir(exist_ok=True)
        prev = prior.get("assets")
        if not (out_dir / "assets" / ver).exists():
            tmp = out_dir / "assets" / f".{ver}.tmp"; shutil.rmtree(tmp, ignore_errors=True)
            shutil.copytree(stage / "assets" / ver, tmp); os.replace(tmp, out_dir / "assets" / ver)
        if _fail_before_entry: raise RuntimeError("injected failure before the commit point")
        library = out_dir / "library.html"
        updating_library = (stage / "library.html").is_file()
        backup = stage / "previous-library.html"
        if updating_library:
            if library.is_file():
                shutil.copyfile(library, backup)
            _atomic_copy(stage / "library.html", library)
        try:
            _atomic_copy(stage / "index.html", out_dir / "index.html")
        except OSError:
            if updating_library:
                if backup.exists():
                    _atomic_copy(backup, library)
                else:
                    library.unlink(missing_ok=True)
            raise
        meta = s["meta"]
        record = {"page": page.id, "state": "published", "reference_month": meta["reference_month"], "first_published_at": meta["first_published_at"], "published_at": now, "run_id": meta["run_id"],
                  "build_id": meta["build_id"], "edition_id": meta.get("edition_id"), "story_revision": story_revision, "assets": ver,
                  "content_hash": hashlib.sha256((out_dir / "index.html").read_bytes()).hexdigest()}
        tmp = out_dir / ".status.json.tmp"; tmp.write_text(json.dumps(record, indent=2) + "\n"); os.replace(tmp, out_dir / "status.json")
        keep = {ver, prev}                                   # keep the previous generation for in-flight readers and recovery
        for d in (out_dir / "assets").iterdir():
            if d.is_dir() and not d.name.startswith(".") and d.name not in keep: shutil.rmtree(d, ignore_errors=True)
        return record
    finally:
        shutil.rmtree(stage, ignore_errors=True)
