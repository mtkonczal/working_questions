"""Reader page assembly (shared shell). Owns prose rendering, chart mounts keyed by OCCURRENCE, header/footer and
draft-vs-published wording. Chart specs arrive already resolved (headline + window) from the collection adapter."""
import hashlib
import html
import json
import os
import shutil
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from markdown_it import MarkdownIt

from .story import Chart, Prose, Parsed

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "public" / "site"
SHARED_ASSET_FILES = [("working-questions.svg", SITE / "working-questions.svg"), ("chartbook.js", SITE / "chartbook.js"), ("theme.css", SITE / "theme.css"),
                      ("style.css", SITE / "style.css"), ("renderer.js", SITE / "renderer.js")]
VENDOR_FILES = [("d3-7.9.0.min.js", SITE / "vendor" / "d3-7.9.0.min.js"), ("plot-0.6.16.umd.min.js", SITE / "vendor" / "plot-0.6.16.umd.min.js")]
ASSET_FILES = SHARED_ASSET_FILES + VENDOR_FILES        # a draft preview copies all of these next to itself
VERSION = "3"   # bump to invalidate caches when assembly markup changes


def _md() -> MarkdownIt:
    # Supported subset: paragraphs, headings, emphasis, links, lists, blockquotes, code. Raw HTML off; images off.
    md = MarkdownIt("commonmark", {"html": False, "linkify": False, "typographer": False})
    md.disable("image")
    return md


def render_prose(text: str) -> str:
    return _md().render(text)


def asset_version(files=None) -> str:
    h = hashlib.sha256(VERSION.encode())
    for name, p in (ASSET_FILES if files is None else files):
        h.update(name.encode()); h.update(p.read_bytes())
    return h.hexdigest()[:10]


def public_asset_version() -> str:
    """Version of the site-level asset directory (public/assets/<hash>/): shared files only; d3 and Plot load from public/site/vendor/."""
    return asset_version(SHARED_ASSET_FILES)


def copy_assets(out_dir: Path, shared: bool = False) -> str:
    """Immutable, versioned asset directory: assets/<hash>/. Re-copying the same version is a no-op.
    A draft preview (shared=False) copies every file, vendor libraries included, next to itself. shared=True copies only the files
    that live in public/assets/<hash>/."""
    files = SHARED_ASSET_FILES if shared else ASSET_FILES
    ver = asset_version(files)
    dest = out_dir / "assets" / ver
    if not dest.exists():
        tmp = out_dir / "assets" / f".{ver}.tmp"
        shutil.rmtree(tmp, ignore_errors=True); tmp.mkdir(parents=True)
        for name, p in files:
            shutil.copyfile(p, tmp / name)
        tmp.rename(dest)
    return ver


esc = html.escape


def _json(obj) -> str:
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")


def _card(b: Chart, r: dict, png_title: str) -> str:
    occ = b.occurrence
    if r.get("status") != "built":
        label = (r.get("status") or "unknown").upper()
        title = r.get("title") or f"{b.collection}/{b.chart_id}"
        return (f'<section class="chart-card pending" id="c-{occ}"><h2>{esc(title)}<span class="status">{esc(label)}</span></h2>'
                f'<p>{esc(r.get("reason") or "Not available in this build.")}</p></section>')
    sp = r["spec"]
    note = ""
    if r.get("window_ok") is False:
        note = f'<p class="cap warn">{esc(r.get("window_reason") or "Saved window is not available.")} Showing the chart default.</p>'
    figure_class = "briefing-figure wide" if len(sp.get("facets") or []) > 2 else "briefing-figure"
    tag = '<span class="status">PROPOSED HEADLINE</span>' if r.get("headline_status") == "proposed" else ""
    headline = f'<h3>{esc(png_title)}{tag}</h3>' if b.show_title else ""
    return (f'<figure class="{figure_class}" id="c-{occ}"><figcaption>{headline}'
            f'<p class="sub">{esc(sp.get("subtitle", ""))}</p></figcaption>'
            f'<div class="mount" data-occ="{occ}"></div>{note}<p class="cap">{esc(sp.get("caption", ""))}</p></figure>')


MOUNT_JS = ('<script>(function(){var S=JSON.parse(document.getElementById("specs").textContent);'
            'document.querySelectorAll(".mount").forEach(function(m){var s=S[m.dataset.occ];if(s)JobsChart.render(m,s)})})()</script>')


def _shell(*, title, body, ver, mode, home_href, footer, scripts, rehearsal=False, asset_href=None, vendor_href=None, libs=True) -> str:
    banner = ('<div class="banner rehearsal">DRAFT preview, not reviewed or published.' + (" REHEARSAL data: a practice pull, not a release vintage." if rehearsal else "") + "</div>") if mode != "published" else ""
    robots = '<meta name="robots" content="noindex">' if mode != "published" else ""
    a = asset_href or f"assets/{ver}"          # draft: assets next to the page; published: the site-level public/assets/<hash>/
    v = vendor_href or a                       # published pages load d3 and Plot straight from public/site/vendor/
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">{robots}'
            f'<title>{esc(title)}</title><link rel="stylesheet" href="{a}/theme.css"><link rel="stylesheet" href="{a}/style.css"></head><body>{banner}'
            f'<header class="site"><div class="wrap"><a class="brand" href="{esc(home_href)}"><img class="wordmark" src="{a}/working-questions.svg" width="1300" height="184" alt="Working Questions home"></a>'
            f'</div></header><main class="wrap">{body}</main>'
            f'<footer class="site"><div class="wrap">{footer}</div></footer>'
            + (f'<script src="{v}/d3-7.9.0.min.js"></script><script src="{v}/plot-0.6.16.umd.min.js"></script><script src="{a}/renderer.js"></script>' if libs else '') + f'{scripts}</body></html>')


def _date(stamp):
    return datetime.fromisoformat(stamp.replace("Z", "+00:00")).astimezone(ZoneInfo("America/New_York")).date()


def _last_updated(stamp):
    if not stamp:
        return ""
    date = _date(stamp)
    return f'<p class="dateline">Last updated <time datetime="{date.isoformat()}">{date:%B} {date.day}, {date.year}</time></p>'


def build_directory(title: str, rows: list, *, asset_href: str, home_href: str, library_label: str = "All graphics") -> str:
    """The page at public/releases/<slug>/index.html: every published edition, newest first. rows: [{"month","published_at","library"}].
    Same shell as the edition pages; no charts, so d3, Plot and renderer.js are not loaded."""
    items = []
    for i, r in enumerate(rows):
        when = ""
        if r.get("published_at"):
            d = _date(r["published_at"]); when = f' · Last published <time datetime="{d.isoformat()}">{d:%B} {d.day}, {d.year}</time>'
        lib = f' · <a href="{esc(r["month"])}/library.html">{esc(library_label)}</a>' if r.get("library") else ""
        latest = " · <strong>Latest</strong>" if i == 0 else ""
        items.append(f'<li><a href="{esc(r["month"])}/index.html">{esc(month_label(r["month"]))}</a>{when}{lib}{latest}</li>')
    body = f'<article class="briefing"><h1>{esc(title)}</h1><ul class="editions">' + "".join(items) + "</ul></article>"
    return _shell(title=title, body=body, ver="", mode="published", home_href=home_href, footer=f"Published editions of {esc(title)}.", scripts="",
                  asset_href=asset_href, libs=False)


MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]


def month_label(ym: str) -> str:
    return f"{MONTHS[int(ym[5:7]) - 1]} {ym[:4]}"


def _edition_nav(nav) -> str:
    """Previous and next published editions as plain text links in the footer. nav: {"prev": (YYYY-MM, href), "next": (YYYY-MM, href)}."""
    out = []
    for key, label in (("prev", "Previous edition"), ("next", "Next edition")):
        if nav and nav.get(key):
            ym, href = nav[key]
            out.append(f'{label}: <a href="{esc(href)}">{esc(month_label(ym))}</a>.')
    if nav and nav.get("all"):
        out.append(f'<a href="{esc(nav["all"])}">All editions</a>.')
    return (" " + " ".join(out)) if out else ""


def build_briefing(page, parsed: Parsed, meta: dict, resolved: dict, *, mode: str, home_href: str, ver: str, library_href: str = "library.html", library_label: str = "All graphics", png_titles=None,
                   asset_href=None, vendor_href=None, nav=None) -> str:
    """meta: {"reference_month","build_id","run_id","edition_id","edition_status","built_at"}; resolved: occurrence -> result."""
    parts, specs = [], {}
    md = _md()
    subhead = ""
    for b in parsed.blocks:
        if isinstance(b, Prose):
            tokens = md.parse(b.text)
            for i, token in enumerate(tokens):
                if token.type == "heading_open" and token.tag == "h2" and token.level == 0:
                    children = tokens[i + 1].children or []
                    subhead = "".join(t.content for t in children if t.type in ("text", "code_inline"))
            parts.append(f'<div class="prose">{md.renderer.render(tokens, md.options, {})}</div>')
        else:
            r = resolved.get(b.occurrence) or {"status": "unknown", "reason": "Not resolved."}
            title = (png_titles or {}).get(b.chart_id) or subhead or (r.get("spec") or {}).get("title", "")
            parts.append(_card(b, r, title))
            if r.get("status") == "built":
                specs[b.occurrence] = {**r["spec"], "png_title": title}
    body = (f'<article class="briefing"><h1>{esc(page.title)}</h1>' + _last_updated(meta.get("published_at")) + "\n".join(parts)
            + f'</article><script id="specs" type="application/json">{_json(specs)}</script>')
    if library_href:
        body += f'<p class="all-graphics-link briefing"><a href="{esc(library_href)}">{esc(library_label)}</a></p>'
    ed = esc(meta.get("edition_id") or "none (neutral titles)")
    tail = (f"Published {esc(meta['published_at'])}." if mode == "published" and meta.get("published_at")
            else f"Edition {ed} ({esc(meta.get('edition_status') or 'n/a')}).")
    srcs = meta.get("sources") or []
    if len(srcs) > 1:       # cross-collection page: show every source's own period
        data = "Sources: " + "; ".join(f"{esc(x['collection'])} {esc(x['reference_month'])} (build <code>{esc(x['build_id'])}</code>)" for x in srcs) + ". "
    else:
        data = f"Data: BLS. Run <code>{esc(meta['run_id'])}</code> (reference {esc(meta['reference_month'])}). Build <code>{esc(meta['build_id'])}</code>. "
    footer = data + (f"Edition {ed}. " if mode == "published" else "") + tail + _edition_nav(nav)
    return _shell(title=page.title, body=body, ver=ver, mode=mode, home_href=home_href,
                  footer=footer, scripts=MOUNT_JS, rehearsal=bool(meta.get("rehearsal")), asset_href=asset_href, vendor_href=vendor_href)


def build_library(meta, body, *, mode, home_href, ver, title="All graphics", rehearsal=False, png_titles=None, editor_page=None, asset_href=None, vendor_href=None, nav=None):
    footer = f"Data: BLS. Build <code>{esc(meta['build_id'])}</code> (reference {esc(meta['reference_month'])})." + _edition_nav(nav)
    editor_script = (f'<script src="/static/editor/png-title.js" data-editor-page="{esc(editor_page)}"></script>' if editor_page else "")
    return _shell(title=title, body=body, ver=ver, mode=mode, home_href=home_href,
                  footer=footer, scripts=editor_script + f'<script id="png-titles" type="application/json">{_json(png_titles or {})}</script>' + MOUNT_JS + f'<script src="{asset_href or f"assets/{ver}"}/chartbook.js"></script>', rehearsal=rehearsal, asset_href=asset_href, vendor_href=vendor_href)


def relhome(out_dir: Path) -> str:
    return os.path.relpath(ROOT / "public" / "index.html", out_dir).replace(os.sep, "/")
