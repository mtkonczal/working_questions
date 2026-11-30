"""Title and answer at the top of a question's story.md, as YAML front matter:

    ---
    title: Are Young People Spending All Their Money on DoorDash?
    answer: No. Households headed by someone under 25 spent ...
    ---
    (story body)

Keeping them in the story file means one file holds everything about a question's text: the Changes panel diffs them with
the body, a per-question commit captures them, the frozen edition records them, and an agent editing the story can update
them. Release pages carry no front matter (their title is in pages.yml; their heading comes from the edition period).
"""
import re

import yaml

FM_RE = re.compile(r"\A---\n(.*?\n)?---[ \t]*(?:\n|\Z)", re.S)
KEYS = ("title", "answer")


def _match(text: str):
    """The front matter block, or None. It counts only when it is YAML key: value lines naming a title or an answer,
    so a story that happens to open with a Markdown rule (---) is never mistaken for front matter."""
    m = FM_RE.match(text or "")
    if not m:
        return None, {}
    try:
        meta = yaml.safe_load(m.group(1) or "")
    except yaml.YAMLError:
        return None, {}
    if not isinstance(meta, dict) or not any(k in meta for k in KEYS):
        return None, {}
    return m, meta


def split(text: str) -> tuple:
    """(meta, body). meta is {} when the file has no front matter. Unknown keys are kept in meta and written back."""
    m, meta = _match(text)
    if not m:
        return {}, text or ""
    return {k: ("" if v is None else str(v) if k in KEYS else v) for k, v in meta.items()}, text[m.end():]


def blank_out(text: str) -> str:
    """The text with its front matter replaced by blank lines, so parsed line numbers still match the file."""
    m, _ = _match(text)
    return text if not m else "\n" * m.group(0).count("\n") + text[m.end():]


def join(meta: dict, body: str) -> str:
    """Front matter (title, answer, then any other keys; blank values dropped) followed by the body. No meta -> the body alone."""
    clean = {k: " ".join(str(meta[k]).split()) for k in KEYS if str(meta.get(k) or "").strip()}
    clean.update({k: v for k, v in meta.items() if k not in KEYS})
    if not clean:
        return body
    head = yaml.safe_dump(clean, sort_keys=False, allow_unicode=True, width=10_000)
    return "---\n" + head + "---\n" + body.lstrip("\n")


def read(path) -> dict:
    try:
        return split(path.read_text())[0] if path.is_file() else {}
    except (OSError, ValueError):
        return {}
