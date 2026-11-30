"""Earlier versions of a page's draft story and a word diff against them, for the editor's Changes panel.

A comparison point ("source") is either a frozen published edition of the page (content/<kind>/<slug>/<key>/story.md)
or a git commit that touched the draft file. The diff is always real `git diff --no-index --word-diff=porcelain` between
that earlier text and the SAVED draft on disk; nothing is approximated in Python or JavaScript. Using --no-index on two
files (the commit's text is written to a temp file first) makes every source work the same way and survives renames.

Source ids come back from the browser, so they are only ever matched against the list this module builds; nothing in a
request becomes a path or a git argument directly. The porcelain parser is adapted from Draftwatch (MIT, same author).
"""
import os
import re
import subprocess
import tempfile
from pathlib import Path

from . import editions

SHA_RE = re.compile(r"^[0-9a-f]{40}$")
MAX_COMMITS = 40


def _git(args, cwd: Path, check=True):
    env = {**os.environ, "GIT_PAGER": "cat", "LC_ALL": "C"}
    r = subprocess.run(["git", "-c", "color.ui=never", "-c", "core.quotepath=off", *args], cwd=cwd, env=env,
                       capture_output=True, text=True, timeout=20)
    if check and r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).strip() or f"git {args[0]} failed")
    return r


def _rel(page) -> str:
    return page.story_path.relative_to(page.root).as_posix()


def sources(page) -> list:
    """Comparison points, newest first within each group: published editions, then commits that touched the draft."""
    out = []
    if editions.page_slug(page):
        ed = editions.editions_dir(page)
        keys = editions.snapshots(ed) if editions.is_question(page) else editions.months(ed)
        for k in reversed(keys):
            if (ed / k / "story.md").is_file():
                out.append({"id": "pub:" + k, "kind": "published", "label": "Published " + k, "key": k})
    r = _git(["log", "--follow", f"-n{MAX_COMMITS}", "--format=%x01%H%x09%ad%x09%s", "--date=format:%Y-%m-%d %H:%M",
              "--name-only", "--", _rel(page)], page.root, check=False)
    if r.returncode == 0:
        for block in r.stdout.split("\x01")[1:]:
            lines = [x for x in block.strip("\n").split("\n") if x.strip()]
            if not lines: continue
            sha, date, subject = (lines[0].split("\t", 2) + ["", ""])[:3]
            path = lines[-1].strip() if len(lines) > 1 else _rel(page)
            if SHA_RE.match(sha):
                out.append({"id": "git:" + sha, "kind": "commit", "label": f"Commit {date} · {subject[:70]}",
                            "sha": sha, "path": path, "date": date, "subject": subject})
    return out


def default_source(srcs: list):
    """Last published edition when there is one (what readers last saw), else the latest commit."""
    return next((s for s in srcs if s["kind"] == "published"), None) or (srcs[0] if srcs else None)


def old_text(page, src: dict) -> str:
    if src["kind"] == "published":
        return (editions.editions_dir(page) / src["key"] / "story.md").read_text()
    r = _git(["show", f"{src['sha']}:{src['path']}"], page.root, check=False)
    if r.returncode != 0:
        raise RuntimeError(f"{src['path']} is not in commit {src['sha'][:7]}")
    return r.stdout


def word_diff(page, src: dict) -> tuple:
    """(segments, counts) for `src` -> the saved draft. Empty segments with zero counts means no change."""
    new = page.story_path if page.story_path.exists() else Path(os.devnull)
    with tempfile.TemporaryDirectory(prefix="wq-diff-") as d:
        old = Path(d) / "earlier.md"; old.write_text(old_text(page, src))
        r = _git(["diff", "--no-index", "-U1000000", "--no-color", "--word-diff=porcelain", "--", str(old), str(new)],
                 page.root, check=False)
    if r.returncode not in (0, 1):                      # git diff exits 1 when the files differ
        raise RuntimeError(r.stderr.strip() or "git diff failed")
    if r.returncode == 0:                               # identical: show the text unchanged
        text = page.story_path.read_text() if page.story_path.exists() else ""
        return _plain(text), {"added": 0, "removed": 0, "hunks": 0}
    segs = parse_word_diff(r.stdout)
    return segs, _counts(segs)


def _plain(text: str) -> list:
    segs = []
    for i, line in enumerate(text.split("\n")):
        if i: segs.append({"type": "newline", "side": "common"})
        if line: segs.append({"type": "context", "text": line})
    return segs


def _counts(segs: list) -> dict:
    words = lambda t: len(t.split())
    added = sum(words(s["text"]) for s in segs if s["type"] == "add")
    removed = sum(words(s["text"]) for s in segs if s["type"] == "del")
    hunks, prev = 0, False                              # a hunk is a run of changes not broken by unchanged text or a shared line end
    for s in segs:
        changed = s["type"] in ("add", "del") or s.get("side") in ("add", "del")
        if changed and not prev: hunks += 1
        prev = changed
    return {"added": added, "removed": removed, "hunks": hunks}


def parse_word_diff(text: str) -> list:
    """Parse `git diff --word-diff=porcelain` output into display segments.

    Body lines after the first `@@`: ` tok` unchanged, `-tok` removed, `+tok` added, `~` end of a display line.
    Segments: {"type": "context"|"add"|"del", "text": s} and {"type": "newline", "side": "common"|"add"|"del"}.
    A line's newline is "add" when the line holds only added tokens, "del" when only removed ones, else "common"
    (the same composition rule Draftwatch uses; a bare blank line is ambiguous in porcelain and reads as common).
    """
    lines = text.split("\n")
    start = next((i + 1 for i, l in enumerate(lines) if l.startswith("@@")), None)
    if start is None:
        return []
    body = lines[start:]
    if body and body[-1] == "":
        body = body[:-1]
    segs, ctx, add, rem = [], False, False, False
    for raw in body:
        if raw == "~":
            side = "common" if ctx or (add and rem) or not (add or rem) else ("add" if add else "del")
            segs.append({"type": "newline", "side": side})
            ctx = add = rem = False
            continue
        if not raw or raw.startswith("@@") or raw.startswith("\\"):
            continue
        p, tok = raw[0], raw[1:]
        if p == " ": segs.append({"type": "context", "text": tok}); ctx = True
        elif p == "+": segs.append({"type": "add", "text": tok}); add = True
        elif p == "-": segs.append({"type": "del", "text": tok}); rem = True
    return segs
