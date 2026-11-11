"""Orchestration: story text + registry + collection adapters -> reader files. Shared by the CLI and the (step 4) web service."""
import hashlib
import importlib
import json
import os
import re
import shutil
from pathlib import Path

from . import assemble, editions, registry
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


def render_files(page, text: str, out_dir: Path, mode: str = "draft", refs: dict | None = None, published_at: str | None = None, png_titles=None, editor_preview=False, prior_publication=None,
                 public_root: Path | None = None, content_root: Path | None = None) -> dict:
    """Write index.html, library.html and the asset directory into out_dir (created if needed). Returns a summary.

    draft:     assets/<hash>/ (everything, vendor libraries included) is copied next to the pages, so a preview is self-contained.
    published: out_dir is a staging folder. Its pages reference the site-level public/assets/<hash>/ and public/site/vendor/ by paths
               relative to their FINAL home, public/releases/<slug>/<YYYY-MM>/, and carry the edition dropdown data."""
    if png_titles is None:
        png_titles = read_png_titles(page)
    r = resolve_page(page, text, refs)
    if r["meta"] is None:
        raise BuildError("; ".join(r["errors"]) or "no data build available")
    month = r["meta"]["reference_month"]
    published = mode == "published"
    pub = public_root or page.root / "public"
    release_dir = (public_root / page.route) if public_root else page.out_dir          # public/releases/<slug>
    # The record of the month being published: first and last published times (rebuilds and republishing keep the original first time).
    prior = prior_publication if prior_publication is not None else (_read_json(release_dir / month / "status.json") or {})
    first = prior.get("first_published_at") or prior.get("published_at")
    r["meta"]["first_published_at"] = first or published_at
    r["meta"]["published_at"] = published_at or prior.get("published_at")
    r["meta"]["sources"] = r.get("sources", [])           # every collection's period is displayed, not just the first
    out_dir.mkdir(parents=True, exist_ok=True)
    if published:
        slug = editions.release_slug(page)
        if not slug: raise BuildError(f"page {page.id}: only releases/<slug> pages are published as editions")
        ver = assemble.copy_assets(out_dir, shared=True)
        final = pub / page.route / month
        asset_href = os.path.relpath(pub / "assets" / ver, final).replace(os.sep, "/")
        vendor_href = os.path.relpath(pub / "site" / "vendor", final).replace(os.sep, "/")
        home = os.path.relpath(pub / "index.html", final).replace(os.sep, "/")
        known = sorted(set(editions.months(editions.editions_dir(page, content_root))) | {month}, reverse=True)   # frozen months, newest first
        ed_info = {"slug": slug, "months": known, "current": month, "frequency": page.frequency}
    else:
        ver = assemble.copy_assets(out_dir)
        asset_href = vendor_href = ed_info = None
        home = assemble.relhome(out_dir)
    index = None
    # Library: neutral titles for every registered chart of the first collection that offers one (none => no library page).
    lib_coll = next((c for c in page.collections if getattr(ADAPTERS[c], "HAS_LIBRARY", False) and c in r["builds"]), None)
    pairs = [("index.html", index)]
    if lib_coll:
        ref = r["builds"][lib_coll]
        body = ADAPTERS[lib_coll].run_resolver(ref, [], root=ROOT, chartbook=True)["chartbook"]
        library = assemble.build_library(ref.public(), body, mode=mode, home_href=home, ver=ver, title=page.library_title, png_titles=png_titles, editor_page=page.id if editor_preview else None,
                                         rehearsal=bool(r["meta"].get("rehearsal")), asset_href=asset_href, vendor_href=vendor_href, editions=ed_info and {**ed_info, "kind": "library.html"}, source=assemble.data_source(lib_coll))
        pairs.insert(0, ("library.html", library))
    # Bundle the frozen build CSV so reader downloads also work on local file URLs.
    for placement in r["parsed"].charts:
        chart = r["resolved"].get(placement.occurrence, {})
        read_csv = getattr(ADAPTERS.get(placement.collection), "chart_csv", None)
        if read_csv and chart.get("status") == "built":
            chart["spec"]["csv"] = read_csv(r["builds"][placement.collection], placement.chart_id)
    index = assemble.build_briefing(page, r["parsed"], r["meta"], r["resolved"], mode=mode, home_href=home, ver=ver, library_href="library.html" if lib_coll else None, library_label=page.library_title, png_titles=png_titles,
                                    asset_href=asset_href, vendor_href=vendor_href, editions=ed_info and {**ed_info, "kind": "index.html"})
    pairs[-1] = ("index.html", index)
    for name, content in pairs:   # entry file last: it is the commit point
        tmp = out_dir / f".{name}.tmp"
        tmp.write_text(content); os.replace(tmp, out_dir / name)
    return {"out": str(out_dir), "meta": r["meta"], "diagnostics": r["parsed"].diagnostics, "assets": ver,
            "charts": len(r["parsed"].charts), "errors": r["errors"], "builds": r["builds"]}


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


def validate_candidate(stage: Path, expect_charts: int, public_root: Path | None = None):
    """A complete candidate must have both pages, its shared asset directory, parseable specs and one mount per built chart.
    The vendor libraries it references are loaded from public/site/vendor/, so they must exist there."""
    public_root = public_root or ROOT / "public"
    idx = (stage / "index.html").read_text()
    m = re.search(r'<script id="specs" type="application/json">(.*?)</script>', idx, re.S)
    if not m: raise ValueError("candidate has no spec block")
    specs = json.loads(m.group(1).replace("<\\/", "</"))
    mounts = len(re.findall(r'class="mount" data-occ="', idx))
    if mounts != len(specs): raise ValueError(f"{mounts} mounts but {len(specs)} specs")
    ver = re.search(r'assets/([0-9a-f]{10})/theme.css', idx).group(1)
    for n, _ in assemble.SHARED_ASSET_FILES:
        if not (stage / "assets" / ver / n).is_file(): raise ValueError(f"missing asset {n}")
    for n, _ in assemble.VENDOR_FILES:
        if not (public_root / "site" / "vendor" / n).is_file(): raise ValueError(f"missing vendor library {n}")
    if 'href="library.html"' in idx and not (stage / "library.html").is_file(): raise ValueError("missing library.html")
    return ver


def _activate(stage: Path, public_root: Path, month_dir: Path, ver: str, record: dict, _fail_before_entry: bool = False) -> None:
    """Add the shared assets (immutable, added first), then replace library.html and, as the commit point, index.html; status.json last.
    A failure before the commit point leaves the previous pages untouched."""
    assets = public_root / "assets"; assets.mkdir(parents=True, exist_ok=True)
    if not (assets / ver).exists():
        tmp = assets / f".{ver}.tmp"; shutil.rmtree(tmp, ignore_errors=True)
        shutil.copytree(stage / "assets" / ver, tmp); os.replace(tmp, assets / ver)
    if _fail_before_entry: raise RuntimeError("injected failure before the commit point")
    month_dir.mkdir(parents=True, exist_ok=True)
    library = month_dir / "library.html"
    updating_library = (stage / "library.html").is_file()
    backup = stage / "previous-library.html"
    if updating_library:
        if library.is_file():
            shutil.copyfile(library, backup)
        _atomic_copy(stage / "library.html", library)
    try:
        _atomic_copy(stage / "index.html", month_dir / "index.html")
    except OSError:
        if updating_library:
            if backup.exists():
                _atomic_copy(backup, library)
            else:
                library.unlink(missing_ok=True)
        raise
    tmp = month_dir / ".status.json.tmp"; tmp.write_text(json.dumps(record, indent=2) + "\n"); os.replace(tmp, month_dir / "status.json")


def publish(page, text: str, refs: dict, story_revision: str, stage_root: Path, public_root: Path | None = None, content_root: Path | None = None,
            _fail_before_entry: bool = False, png_titles=None) -> dict:
    """Publish reference month YYYY-MM of a releases/<slug> page. Stage a complete candidate, validate it, then activate:
      public/releases/<slug>/<YYYY-MM>/{index.html, library.html, status.json}   (commit point = atomic replace of index.html)
      content/releases/<slug>/<YYYY-MM>/                                          the frozen edition (see editions.py)
      public/releases/<slug>/index.html (the redirect to the newest edition) and public/releases/index.json
    Republishing a month overwrites that month only; a new month never touches an older one. Assets are immutable and added first,
    so a failure at any earlier step leaves the previous page and its assets untouched. status.json is written after the commit."""
    import datetime, secrets
    public_root = public_root or ROOT / "public"
    slug = editions.release_slug(page)
    if not slug:
        raise BuildError(f"page {page.id}: only releases/<slug> pages are published as editions (route {page.route})")
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for coll, ref in (refs or {}).items():       # a rehearsal pull is practice data: previewable, never publishable
        if getattr(ref, "preview_only", False):
            raise BuildError(f"{coll} build {ref.build_id} is DRAFT ONLY; validation review is required before publication")
        if getattr(ref, "rehearsal", False):
            raise BuildError(f"{coll} build {ref.build_id} is a REHEARSAL build and cannot be published")
    titles = png_titles if png_titles is not None else read_png_titles(page)
    stage = stage_root / secrets.token_hex(6)
    try:
        s = render_files(page, text, stage, mode="published", refs=refs, published_at=now, png_titles=titles, public_root=public_root, content_root=content_root)
        ver = validate_candidate(stage, s["charts"], public_root)
        if len(s["builds"]) != 1:
            raise BuildError("a release edition freezes exactly one collection's build")
        coll, ref = next(iter(s["builds"].items()))
        meta = s["meta"]; month = meta["reference_month"]
        record = {"page": page.id, "collection": coll, "state": "published", "reference_month": month, "first_published_at": meta["first_published_at"], "published_at": now,
                  "run_id": meta["run_id"], "build_id": meta["build_id"], "edition_id": meta.get("edition_id"), "story_revision": story_revision, "assets": ver,
                  "content_hash": hashlib.sha256((stage / "index.html").read_bytes()).hexdigest(), "built_at": ref.built_at, "retrieved_at": ref.retrieved_at}
        frozen = editions.stage_frozen(stage / "_frozen", text=text, png_titles=titles, record=record, source_build_dir=ADAPTERS[coll].build_dir(ref),
                                       headlines=Path(ref.edition) if ref.edition else None)
        month_dir = public_root / page.route / month
        _activate(stage, public_root, month_dir, ver, record, _fail_before_entry)
        editions.place_frozen(frozen, editions.editions_dir(page, content_root) / month)
        editions.refresh_indexes(public_root, {slug: page.title}, {slug: page.frequency})
        return record
    finally:
        shutil.rmtree(stage, ignore_errors=True)


def rebuild_site(pages: dict, public_root: Path | None = None, content_root: Path | None = None) -> dict:
    """Regenerate every published reader page from the frozen editions, then rewrite the redirects and releases/index.json and delete
    public/assets/<hash>/ folders no page references. Published times come from edition.json, never from the clock, so a rebuild is
    reproducible. Chart data come from each edition's own build/ (hashes verified). Nothing under content/ is modified.
    NOT self-contained: the resolver also reads the current working tree, namely the CURRENT collections/<name>/charts/*.yml (seq, section, title_neutral and, for jobs, the series and seasonal fields that jobs_credit turns into the caption), the CURRENT collections/<name>/config.yml library labels, collections/jobs/R/hooks.R, and public/site/ and assemble.py for markup and assets. A later edit to any of
    these changes older editions on the next rebuild (open decision: freeze a registry and config snapshot into each edition)."""
    import tempfile
    from .adapters.base import BuildRef, verify_hashes
    public_root = public_root or ROOT / "public"
    done = []
    for page in pages.values():
        slug = editions.release_slug(page)
        if not slug: continue
        ed_dir = editions.editions_dir(page, content_root)
        for month in editions.months(ed_dir):
            fz = ed_dir / month
            rec = json.loads((fz / "edition.json").read_text())
            verify_hashes(fz / "build")
            ref = BuildRef(rec["build_id"], rec["run_id"], rec["reference_month"], rec.get("built_at", ""), edition_id=rec.get("edition_id"),
                           retrieved_at=rec.get("retrieved_at"), dir=str(fz / "build"))
            ref.edition = str(fz / "headlines.yml") if (fz / "headlines.yml").is_file() else None
            ref.rehearsal = False; ref.preview_only = False
            text = (fz / "story.md").read_text(); titles = _read_json(fz / "png-titles.json") or {}
            with tempfile.TemporaryDirectory() as td:
                stage = Path(td) / "stage"
                s = render_files(page, text, stage, mode="published", refs={rec["collection"]: ref}, published_at=rec["published_at"], png_titles=titles,
                                 prior_publication={"first_published_at": rec.get("first_published_at"), "published_at": rec["published_at"]},
                                 public_root=public_root, content_root=content_root)
                ver = validate_candidate(stage, s["charts"], public_root)
                status = {**rec, "assets": ver, "content_hash": hashlib.sha256((stage / "index.html").read_bytes()).hexdigest()}
                _activate(stage, public_root, public_root / page.route / month, ver, status)
            done.append(f"{slug}/{month}")
    titles = {editions.release_slug(p): p.title for p in pages.values() if editions.release_slug(p)}
    editions.refresh_indexes(public_root, titles, {editions.release_slug(p): p.frequency for p in pages.values() if editions.release_slug(p)})
    return {"rebuilt": done, "pruned_assets": editions.prune_assets(public_root)}
