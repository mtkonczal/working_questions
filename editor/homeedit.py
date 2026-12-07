"""Homepage edit view, served only by the local editor at /home-edit. Nothing here is written into public/ except the text edits themselves.

Static text (masthead, section headings and decks, release names, visualization titles) is edited straight into public/index.html, which is
hand-written. The question list is not: questions.sync_homepage regenerates it from each story's front matter, so question titles and answers are
saved there (see server.py) and never into the HTML.

An editable element is one inside <main>, outside the generated question list, whose tag is in TAGS and whose content is plain text (no child
tags). Elements are keyed by their position in that list. A save names the key and the text the browser showed; the server re-finds the element
in the current file and refuses when the text there differs, so an edit never lands on the wrong element after the file changed.
"""
import html
import json
import os
import re
from html.parser import HTMLParser
from pathlib import Path

TAGS = {"h1", "h2", "h3", "p", "a", "span", "dt"}
SKIP_CLASSES = {"question-list",       # generated from the question registry
                "question-tabs-bar",   # generated topic tabs inside The Big Questions
                "question-filter-row", # client-side filter row inside The Big Questions
                "status"}              # release months: home.js fills them from releases/index.json
VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}
ASSETS = ('<link rel="stylesheet" href="/static/editor/home-edit.css">'
          '<script src="/static/editor/home-edit.js" defer></script>')


class Conflict(Exception):
    pass


def norm(text: str) -> str:
    return " ".join(str(text or "").split())


class _Spans(HTMLParser):
    """Source offsets of every editable element's content, in document order."""
    def __init__(self, src: str):
        super().__init__(convert_charrefs=False)
        self.src = src
        self.line_starts = [0] + [m.end() for m in re.finditer(r"\n", src)]
        self.stack, self.spans = [], []

    def _offset(self) -> int:
        line, col = self.getpos()
        return self.line_starts[line - 1] + col

    def handle_starttag(self, tag, attrs):
        if self.stack: self.stack[-1]["child"] = True
        if tag in VOID: return
        classes = set((dict(attrs).get("class") or "").split())
        self.stack.append({"tag": tag, "classes": classes, "start": self._offset() + len(self.get_starttag_text()), "child": False})

    def handle_startendtag(self, tag, attrs):
        if self.stack: self.stack[-1]["child"] = True

    def handle_endtag(self, tag):
        if not any(e["tag"] == tag for e in self.stack): return      # stray end tag
        while self.stack:
            e = self.stack.pop()
            if e["tag"] == tag: break
        end = self._offset()
        if (e["tag"] in TAGS and not e["child"] and any(a["tag"] == "main" for a in self.stack)
                and not any(a["classes"] & SKIP_CLASSES for a in self.stack + [e])):
            raw = self.src[e["start"]:end]
            if norm(html.unescape(raw)): self.spans.append((e["start"], end))


def spans(src: str) -> list:
    """[(start, end)] of each editable element's content in `src`, in document order."""
    p = _Spans(src); p.feed(src); p.close()
    return p.spans


def annotate(src: str) -> str:
    """The homepage as the edit view serves it: each editable element tagged data-wq-edit="<key>", and the edit script and styles added."""
    out = src
    for key, (start, _) in reversed(list(enumerate(spans(src)))):
        gt = start - 1                                               # the start tag's closing ">"
        out = out[:gt] + f' data-wq-edit="{key}"' + out[gt:]
    return out.replace("</body>", ASSETS + "\n</body>", 1)


def replace_text(src: str, key: int, previous: str, text: str) -> str:
    """`src` with editable element `key` holding plain `text`. Leading and trailing whitespace in the source is kept so diffs stay word-level."""
    new = norm(text)
    if not new: raise ValueError("Text cannot be empty. Ask for a layout change to remove an element.")
    found = spans(src)
    if not (0 <= key < len(found)): raise Conflict("The homepage changed on disk. Reload to edit the current version.")
    start, end = found[key]
    raw = src[start:end]
    if norm(html.unescape(raw)) != norm(previous): raise Conflict("This text changed on disk. Reload to edit the current version.")
    if new == norm(previous): return src
    lead, trail = re.match(r"\s*", raw).group(), re.search(r"\s*$", raw).group()
    return src[:start] + lead + html.escape(new, quote=False) + trail + src[end:]


def save_text(homepage: Path, key: int, previous: str, text: str) -> str:
    """Apply replace_text to the file on disk (atomic rename). Returns the saved text."""
    src = homepage.read_text(encoding="utf-8")
    out = replace_text(src, key, previous, text)
    if out != src:
        tmp = homepage.with_name(f".{homepage.name}.tmp")
        tmp.write_text(out, encoding="utf-8"); os.replace(tmp, homepage)
    return norm(text)


# ---- subpages (question and release drafts): /edit/<page-id> renders the draft with source line ranges and saves Markdown back into story.md

PAGE_ASSETS = ('<link rel="stylesheet" href="/static/editor/home-edit.css">'
               '<script src="/static/editor/page-edit.js" defer></script>')


def inject_page(src: str, info: dict) -> str:
    """A rendered draft page with the subpage edit script added. `info` (page id, title, kind, revision) is handed to the script as JSON."""
    data = json.dumps(info).replace("<", "\\u003c")
    return src.replace("</body>", f'<script id="wq-page" type="application/json">{data}</script>{PAGE_ASSETS}\n</body>', 1)


def splice_lines(text: str, start: int, end: int, previous: str, new: str) -> str:
    """`text` with 1-based lines start..end replaced by `new` (Markdown). The range must still read `previous`. Blank lines that close the range
    are kept, so the next block stays separated; an empty `new` deletes the block and one of the blank lines around it."""
    lines = text.split("\n")
    if not (1 <= start <= end <= len(lines)): raise Conflict("The story changed on disk. Reload to edit the current version.")
    old = lines[start - 1:end]
    if "\n".join(old).rstrip() != str(previous).rstrip(): raise Conflict("This passage changed on disk. Reload to edit the current version.")
    keep = 0
    while keep < len(old) and not old[len(old) - 1 - keep].strip(): keep += 1
    stop = end - keep                                                # last non-blank line of the range
    body = str(new).replace("\r\n", "\n").strip("\n")
    if body.strip():
        return "\n".join(lines[:start - 1] + body.split("\n") + lines[stop:])
    head, tail = lines[:start - 1], lines[stop:]
    if head and not head[-1].strip() and tail and not tail[0].strip(): tail = tail[1:]
    return "\n".join(head + tail)
