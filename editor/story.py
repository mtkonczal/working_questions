"""Story source format: plain Markdown plus block-level chart directives.

    {{chart <collection>/<chart-id> window=<id>}}      (window optional)

The text file is the source of truth and is never regenerated from a parsed form: save writes exactly what the
editor holds. This parser only READS it into ordered prose and chart placements and reports diagnostics.
A directive is recognised only on a line of its own, outside fenced code and indented code. Anything that looks like a
directive but is malformed stays in the prose as literal text and is reported (never silently dropped).
"""
import re
from dataclasses import dataclass, field

from .frontmatter import blank_out

DIRECTIVE = re.compile(r"^\{\{chart\s+([a-z0-9][a-z0-9_-]*)/([A-Za-z0-9][A-Za-z0-9_.-]*)(?:\s+window=([A-Za-z0-9_-]+))?(\s+show-title)?\s*\}\}\s*$")
EMBED_DIRECTIVE = re.compile(r"^\{\{embed\s+lab/([a-z0-9][a-z0-9-]*)\s*\}\}\s*$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")


@dataclass
class Chart:
    collection: str
    chart_id: str
    window: str | None
    line: int            # 1-based source line
    occurrence: str = ""
    show_title: bool = False


@dataclass
class Embed:
    slug: str
    line: int            # 1-based source line


@dataclass
class Prose:
    text: str
    line: int


@dataclass
class Parsed:
    blocks: list = field(default_factory=list)       # Prose | Chart, in source order
    diagnostics: list = field(default_factory=list)  # {"line", "level", "message"}

    @property
    def charts(self):
        return [b for b in self.blocks if isinstance(b, Chart)]


def directive_text(collection: str, chart_id: str, window: str | None = None, show_title: bool = False) -> str:
    return "{{chart %s/%s%s%s}}" % (collection, chart_id, f" window={window}" if window else "", " show-title" if show_title else "")


def parse(text: str) -> Parsed:
    lines = blank_out(text).split("\n")          # a question's title/answer front matter is not story text
    out, buf, buf_start = Parsed(), [], 1
    fence = None  # (char, length) while inside a fenced block

    def flush():
        nonlocal buf
        body = "\n".join(buf)
        if body.strip():
            out.blocks.append(Prose(body.strip("\n"), buf_start))
        buf = []

    for i, raw in enumerate(lines, start=1):
        m = FENCE.match(raw)
        if fence:
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= fence[1] and raw.strip() == m.group(1):
                fence = None
            buf.append(raw); continue
        if m:
            fence = (m.group(1)[0], len(m.group(1)))
            if not any(x.strip() for x in buf):
                buf, buf_start = [], i
            buf.append(raw)
            continue
        indented = raw.startswith("    ") or raw.startswith("\t")
        looks_embed = raw.lstrip().startswith("{{embed") and not indented
        if looks_embed:
            em = EMBED_DIRECTIVE.match(raw)
            prev_blank = i == 1 or not lines[i - 2].strip()
            next_blank = i == len(lines) or not lines[i].strip()
            if em and prev_blank and next_blank:
                flush()
                out.blocks.append(Embed(em.group(1), i))
                buf_start = i + 1
                continue
            why = ("directive must be on its own line, with a blank line above and below" if em
                   else "malformed embed directive; expected {{embed lab/<slug>}}")
            out.diagnostics.append({"line": i, "level": "error", "message": why})
        looks = raw.lstrip().startswith("{{chart") and not indented
        if looks:
            d = DIRECTIVE.match(raw)
            prev_blank = i == 1 or not lines[i - 2].strip()
            next_blank = i == len(lines) or not lines[i].strip()
            if d and prev_blank and next_blank:
                flush()
                out.blocks.append(Chart(d.group(1), d.group(2), d.group(3), i, show_title=bool(d.group(4))))
                buf_start = i + 1
                continue
            why = ("directive must be on its own line, with a blank line above and below" if d
                   else "malformed chart directive; expected {{chart <collection>/<chart-id> window=<id>}}")
            out.diagnostics.append({"line": i, "level": "error", "message": why})
        if raw.strip() and not any(x.strip() for x in buf):
            buf, buf_start = [], i
        buf.append(raw)
    if fence:
        out.diagnostics.append({"line": len(lines), "level": "warning", "message": "unclosed code fence"})
    flush()
    for n, c in enumerate(out.charts, start=1):
        c.occurrence = f"o{n}"
    return out
