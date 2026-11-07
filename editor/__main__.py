"""python3 -m editor <command>   (run from the repository root, inside editor/.venv for the Markdown/YAML dependencies)

  preview --page jobs [--out DIR]   static preview of the saved story into DIR (default .editor-work/preview/<page>)
  seed --page jobs                  one-time story seed from the curated edition (never overwrites)
  pointer --build <build-id>        write jobs/work/released.json for a validated build (used by release.sh)
"""
import argparse
import sys
from pathlib import Path

from . import registry


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="python3 -m editor")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("preview", "seed"):
        p = sub.add_parser(name); p.add_argument("--page", required=True); p.add_argument("--out")
    p = sub.add_parser("pointer"); p.add_argument("--build", required=True)
    a = ap.parse_args(argv)
    if a.cmd == "pointer":
        from .adapters import jobs
        try:
            print(jobs.write_pointer(a.build)); return 0
        except jobs.BuildError as e:
            print(f"pointer NOT written: {e}", file=sys.stderr); return 1
    from . import service
    pages, _ = registry.load()
    if a.page not in pages:
        print(f"unknown page {a.page!r}; registered: {', '.join(pages)}", file=sys.stderr); return 2
    page = pages[a.page]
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
