"""python3 -m editor <command>   (run from the repository root, inside editor/.venv for the Markdown/YAML dependencies)

  preview --page jobs [--out DIR]   static preview of the saved story into DIR (default .editor-work/preview/<page>)
  seed --page jobs                  one-time story seed from the curated edition (never overwrites)
  rollover --page cpi               new reference month: archive the story, keep section order and chart IDs, blank the prose; same month: no change
  [serve] [PAGE] [--open] [--port N]  local browser editor; PAGE (e.g. jobs) opens that page, none opens the page list
  pointer --build <build-id>        write collections/jobs/work/released.json for a validated build (used by release.sh)
  rebuild-site                      regenerate every published page in public/ from the frozen editions in content/releases/, rewrite the
                                    directory pages and releases/index.json, delete unreferenced public/assets/<hash>/ (offline, reproducible)
"""
import argparse
import sys
from pathlib import Path



def _ensure_venv():
    """`python3 -m editor` from the repo root works without activating the venv: re-exec inside editor/.venv if needed."""
    import importlib.util, os
    venv_py = Path(__file__).resolve().parent / ".venv" / "bin" / "python"
    if importlib.util.find_spec("markdown_it") is None or importlib.util.find_spec("yaml") is None:
        if venv_py.exists() and Path(sys.executable).resolve() != venv_py.resolve():
            os.execv(str(venv_py), [str(venv_py), "-m", "editor", *sys.argv[1:]])
        sys.exit("Missing dependencies. One-time setup:  python3 -m venv editor/.venv && editor/.venv/bin/pip install -r editor/requirements.txt")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="python3 -m editor")
    sub = ap.add_subparsers(dest="cmd")
    for name in ("preview", "seed", "rollover"):
        p = sub.add_parser(name); p.add_argument("--page", required=True); p.add_argument("--out")
    p = sub.add_parser("serve"); p.add_argument("page_name", nargs="?", metavar="PAGE"); p.add_argument("--page"); p.add_argument("--port", type=int, default=8767); p.add_argument("--open", action="store_true", help="open the browser (reuses a running editor)")
    p = sub.add_parser("pointer"); p.add_argument("--build", required=True)
    sub.add_parser("rebuild-site")
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or (argv[0] not in ("preview", "seed", "rollover", "serve", "pointer", "rebuild-site", "-h", "--help")):
        argv = ["serve"] + argv        # `python3 -m editor [--page jobs]` serves the editor
    a = ap.parse_args(argv)
    if a.cmd not in ("pointer",):
        _ensure_venv()           # pointer uses only the standard library (release.sh may call it without the venv)
        from . import registry
    if a.cmd == "pointer":
        from .adapters import jobs
        try:
            print(jobs.write_pointer(a.build)); return 0
        except jobs.BuildError as e:
            print(f"pointer NOT written: {e}", file=sys.stderr); return 1
    if a.cmd == "serve":
        from . import server
        page = a.page_name or a.page
        if page and page not in registry.load()[0]:
            print(f"unknown page {page!r}; registered: {', '.join(registry.load()[0])}", file=sys.stderr); return 2
        server.serve(a.port, page, a.open); return 0
    from . import service
    pages, _ = registry.load()
    if a.cmd == "rebuild-site":
        res = service.rebuild_site(pages)
        print(f"rebuilt {len(res['rebuilt'])} edition(s): {', '.join(res['rebuilt']) or 'none'}; pruned assets: {', '.join(res['pruned_assets']) or 'none'}"); return 0
    if a.page not in pages:
        print(f"unknown page {a.page!r}; registered: {', '.join(pages)}", file=sys.stderr); return 2
    page = pages[a.page]
    if a.cmd == "rollover":
        import yaml
        adapter = service.ADAPTERS[page.collections[0]]
        ref = adapter.resolve_build()
        d = registry.ROOT / "collections" / page.collections[0] / "briefing_default.yml"
        ids = (yaml.safe_load(d.read_text()) or {}).get("charts", []) if d.exists() else []
        print(service.rollover_story(page, ref, ids)); return 0
    if a.cmd == "seed":
        from .adapters import jobs
        ref = jobs.resolve_build()
        if not ref.edition:
            print("no curated edition matches the selected build", file=sys.stderr); return 1
        print(service.seed_story(page, Path(ref.edition))); return 0
    out = Path(a.out) if a.out else registry.ROOT / ".editor-work" / "preview" / page.id
    s = service.render_files(page, service.read_story(page), out)
    print(f"preview written: {out}/index.html  (reference {s['meta']['reference_month']}, build {s['meta']['build_id']}, {s['charts']} charts)")
    for d in s["diagnostics"]:
        print(f"  line {d['line']}: {d['level']}: {d['message']}")
    return 0



if __name__ == "__main__":
    sys.exit(main())
