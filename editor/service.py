"""Orchestration: story text + registry + collection adapters -> reader files. Shared by the CLI and the (step 4) web service."""
import os
import re
from pathlib import Path

from . import assemble, registry
from .adapters import jobs as jobs_adapter
from .story import Chart, directive_text, parse

ROOT = registry.ROOT
ADAPTERS = {"jobs": jobs_adapter}


def read_story(page) -> str:
    return page.story_path.read_text() if page.story_path.exists() else ""


def resolve_page(page, text: str, min_reference_month: str | None = None) -> dict:
    """Parse the story and resolve every placement against its collection's selected build. No files written."""
    parsed = parse(text)
    result = {"parsed": parsed, "meta": None, "resolved": {}, "errors": [], "builds": {}}
    for coll in page.collections:
        adapter = ADAPTERS[coll]
        mine = [c for c in parsed.charts if c.collection == coll]
        try:
            ref = adapter.resolve_build(ROOT, min_reference_month)
            out = adapter.run_resolver(ref, [{"occurrence": c.occurrence, "chart_id": c.chart_id, "window": c.window} for c in mine])
        except jobs_adapter.BuildError as e:
            result["errors"].append(f"{coll}: {e}")
            for c in mine:
                result["resolved"][c.occurrence] = {"status": "unavailable", "reason": f"No eligible {coll} build: {e}"}
            continue
        result["builds"][coll] = ref
        result["resolved"].update(out["results"])
        result["meta"] = result["meta"] or {"reference_month": ref.reference_month, "build_id": ref.build_id, "run_id": ref.run_id,
                                            "edition_id": out.get("edition_id"), "edition_status": out.get("edition_status"), "built_at": ref.built_at}
    for c in parsed.charts:
        if c.collection not in page.collections:
            result["resolved"][c.occurrence] = {"status": "unknown", "reason": f"Collection '{c.collection}' is not allowed on page '{page.id}'."}
            parsed.diagnostics.append({"line": c.line, "level": "error", "message": f"collection '{c.collection}' not allowed on this page"})
    return result


def render_files(page, text: str, out_dir: Path, mode: str = "draft") -> dict:
    """Write index.html, library.html and versioned assets into out_dir (created if needed). Returns a summary."""
    r = resolve_page(page, text)
    if r["meta"] is None:
        raise jobs_adapter.BuildError("; ".join(r["errors"]) or "no data build available")
    ref = r["builds"]["jobs"]
    out_dir.mkdir(parents=True, exist_ok=True)
    ver = assemble.copy_assets(out_dir)
    home = assemble.relhome(out_dir)
    index = assemble.build_briefing(page, r["parsed"], r["meta"], r["resolved"], mode=mode, home_href=home, ver=ver)
    # Library: neutral titles for every registered chart (no edition), full spec data for built charts.
    import copy
    lib_ref = copy.copy(ref); lib_ref.edition = None
    listing = jobs_adapter.run_resolver(lib_ref, [], library=True, root=ROOT)["library"]
    built = [c["id"] for c in listing if c["status"] == "built"]
    lib = jobs_adapter.run_resolver(lib_ref, [{"occurrence": i, "chart_id": i} for i in built], root=ROOT)["results"]
    library = assemble.build_library(page, r["meta"], listing, {k: v["spec"] for k, v in lib.items() if v.get("status") == "built"}, mode=mode, home_href=home, ver=ver)
    for name, content in (("library.html", library), ("index.html", index)):   # entry file last: it is the commit point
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
