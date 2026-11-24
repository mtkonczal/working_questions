"""About page: content/about/about.md is the source of truth; `python3 -m editor about publish` renders it to public/about/index.html.

The file is plain Markdown (paragraphs, ## headings, emphasis, links, lists, blockquotes). The page title, the link back home and the
look come from the template here and public/site/about.css, so editing the text never touches layout. Raw HTML and images are disabled,
the same as story pages. Nothing here reads the clock or the network.
"""
import html
import os
import shutil
import subprocess
import sys
from pathlib import Path

from .assemble import render_prose

ROOT = Path(__file__).resolve().parent.parent
TITLE = "About this page"
SOURCE = Path("content") / "about" / "about.md"
OUTPUT = Path("public") / "about" / "index.html"


class AboutError(Exception):
    pass


def source_path(root: Path = ROOT) -> Path:
    return root / SOURCE


def render(markdown_text: str) -> str:
    body = render_prose(markdown_text)
    return (
        '<!doctype html>\n<html lang="en"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        '<meta name="robots" content="noindex">'
        f'<title>{html.escape(TITLE)}</title>'
        '<link rel="stylesheet" href="../site/theme.css"><link rel="stylesheet" href="../site/about.css"></head>\n'
        '<body><main class="about">'
        '<p class="back"><a href="../index.html">Working Questions</a></p>'
        f'<h1>{html.escape(TITLE)}</h1>'
        f'<div class="prose">{body}</div>'
        '</main></body></html>\n'
    )


def publish(root: Path = ROOT) -> Path:
    src = source_path(root)
    if not src.is_file():
        raise AboutError(f"{SOURCE} not found")
    text = src.read_text(encoding="utf-8")
    if not text.strip():
        raise AboutError(f"{SOURCE} is empty; refusing to publish a blank page")
    out = root / OUTPUT
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_name(out.name + ".tmp")
    tmp.write_text(render(text), encoding="utf-8")
    os.replace(tmp, out)          # atomic: a failed render never leaves a half-written page
    return out


def edit(root: Path = ROOT) -> int:
    """Open the source in $VISUAL/$EDITOR (waits, then publishes), else the system text editor (does not wait)."""
    src = source_path(root)
    if not src.is_file():
        raise AboutError(f"{SOURCE} not found")
    cmd = os.environ.get("VISUAL") or os.environ.get("EDITOR")
    if cmd:
        import shlex
        rc = subprocess.call(shlex.split(cmd) + [str(src)])
        if rc == 0:
            print(f"published {publish(root).relative_to(root)}")
        return rc
    opener = ["open", "-t"] if sys.platform == "darwin" else [shutil.which("xdg-open") or "xdg-open"]
    subprocess.call(opener + [str(src)])
    print(f"opened {SOURCE}; when you save, run: python3 -m editor about publish")
    return 0
