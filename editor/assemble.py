"""Reader page assembly (shared shell). Owns prose rendering, chart mounts keyed by OCCURRENCE, header/footer and
draft-vs-published wording. Chart specs arrive already resolved (headline + window) from the collection adapter."""
import hashlib
import html
import json
import os
import shutil
from pathlib import Path

from markdown_it import MarkdownIt

from .story import Chart, Prose, Parsed

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
ASSET_FILES = [("theme.css", SITE / "theme.css"), ("style.css", SITE / "style.css"), ("renderer.js", SITE / "renderer.js"),
               ("d3-7.9.0.min.js", SITE / "vendor" / "d3-7.9.0.min.js"), ("plot-0.6.16.umd.min.js", SITE / "vendor" / "plot-0.6.16.umd.min.js")]
VERSION = "2"   # bump to invalidate caches when assembly markup changes


def _md() -> MarkdownIt:
    # Supported subset: paragraphs, headings, emphasis, links, lists, blockquotes, code. Raw HTML off; images off.
    md = MarkdownIt("commonmark", {"html": False, "linkify": False, "typographer": False})
    md.disable("image")
    return md


def render_prose(text: str) -> str:
    return _md().render(text)


def asset_version() -> str:
    h = hashlib.sha256(VERSION.encode())
    for name, p in ASSET_FILES:
        h.update(name.encode()); h.update(p.read_bytes())
    return h.hexdigest()[:10]


def copy_assets(out_dir: Path) -> str:
    """Immutable, versioned asset directory: assets/<hash>/. Re-copying the same version is a no-op."""
    ver = asset_version()
    dest = out_dir / "assets" / ver
    if not dest.exists():
        tmp = out_dir / "assets" / f".{ver}.tmp"
        shutil.rmtree(tmp, ignore_errors=True); tmp.mkdir(parents=True)
        for name, p in ASSET_FILES:
            shutil.copyfile(p, tmp / name)
        tmp.rename(dest)
    return ver


esc = html.escape


def _json(obj) -> str:
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")


def _card(b: Chart, r: dict) -> str:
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
    tag = '<span class="status">PROPOSED HEADLINE</span>' if r.get("headline_status") == "proposed" else ""
    return (f'<figure class="briefing-figure" id="c-{occ}"><figcaption><h2>{esc(sp["title"])}{tag}</h2>'
            f'<p class="sub">{esc(sp.get("subtitle", ""))}</p></figcaption>'
            f'<div class="mount" data-occ="{occ}"></div>{note}<p class="cap">{esc(sp.get("caption", ""))}</p></figure>')


MOUNT_JS = ('<script>(function(){var S=JSON.parse(document.getElementById("specs").textContent);'
            'document.querySelectorAll(".mount").forEach(function(m){var s=S[m.dataset.occ];if(s)JobsChart.render(m,s)})})()</script>')


def _shell(*, title, body, ver, mode, home_href, nav_index, nav_library, footer, scripts) -> str:
    banner = '<div class="banner rehearsal">DRAFT preview, not reviewed or published.</div>' if mode != "published" else ""
    robots = '<meta name="robots" content="noindex">' if mode != "published" else ""
    home = f'<a class="home-link" href="{esc(home_href)}">Working Questions</a>' if home_href else ""
    a = f"assets/{ver}"
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">{robots}'
            f'<title>{esc(title)}</title><link rel="stylesheet" href="{a}/theme.css"><link rel="stylesheet" href="{a}/style.css"></head><body>{banner}'
            f'<header class="site"><div class="wrap"><a class="brand" href="{esc(nav_index)}">Mike Konczal</a><nav>{home}<a href="{esc(nav_index)}">Latest briefing</a>'
            f'{f"<a href=" + chr(34) + esc(nav_library) + chr(34) + ">Chart library</a>" if nav_library else ""}</nav></div></header><main class="wrap">{body}</main>'
            f'<footer class="site"><div class="wrap">{footer}</div></footer>'
            f'<script src="{a}/d3-7.9.0.min.js"></script><script src="{a}/plot-0.6.16.umd.min.js"></script><script src="{a}/renderer.js"></script>{scripts}</body></html>')


def build_briefing(page, parsed: Parsed, meta: dict, resolved: dict, *, mode: str, home_href: str, ver: str, library_href: str = "library.html") -> str:
    """meta: {"reference_month","build_id","run_id","edition_id","edition_status","built_at"}; resolved: occurrence -> result."""
    parts, specs = [], {}
    for b in parsed.blocks:
        if isinstance(b, Prose):
            parts.append(f'<div class="prose">{render_prose(b.text)}</div>')
        else:
            r = resolved.get(b.occurrence) or {"status": "unknown", "reason": "Not resolved."}
            parts.append(_card(b, r))
            if r.get("status") == "built":
                specs[b.occurrence] = r["spec"]
    dateline = (f"Data for {esc(meta['reference_month'])} (BLS). " if len(meta.get("sources") or []) <= 1 else
                "Data periods: " + ", ".join(f"{esc(x['collection'])} {esc(x['reference_month'])}" for x in meta["sources"]) + ". ")
    dateline += f"{'Draft' if mode != 'published' else 'Published'} edition."
    body = (f'<article class="briefing"><h1>{esc(page.title)}</h1>' + f"<p class='dateline'>{dateline}</p>" + "\n".join(parts)
            + f'</article><script id="specs" type="application/json">{_json(specs)}</script>')
    ed = esc(meta.get("edition_id") or "none (neutral titles)")
    tail = (f"Published {esc(meta['published_at'])}." if mode == "published" and meta.get("published_at")
            else f"Edition {ed} ({esc(meta.get('edition_status') or 'n/a')}).")
    srcs = meta.get("sources") or []
    if len(srcs) > 1:       # cross-collection page: show every source's own period
        data = "Sources: " + "; ".join(f"{esc(x['collection'])} {esc(x['reference_month'])} (build <code>{esc(x['build_id'])}</code>)" for x in srcs) + ". "
    else:
        data = f"Data: BLS. Run <code>{esc(meta['run_id'])}</code> (reference {esc(meta['reference_month'])}). Build <code>{esc(meta['build_id'])}</code>. "
    footer = data + (f"Edition {ed}. " if mode == "published" else "") + tail
    return _shell(title=page.title, body=body, ver=ver, mode=mode, home_href=home_href, nav_index="index.html", nav_library=library_href,
                  footer=footer, scripts=MOUNT_JS)


def build_library(page, meta: dict, listing: list, specs: dict, *, mode: str, home_href: str, ver: str) -> str:
    cards = []
    for ch in listing:
        st = ch["status"]
        if st == "built" and ch["id"] in specs:
            inner = f'<div class="mount" data-occ="{esc(ch["id"])}"></div>'
        else:
            inner = f'<p>{esc(ch.get("reason") or "Not built.")}</p>'
        last = ch.get("latest_observation") or "n/a"
        cards.append(f'<section class="chart-card{"" if st == "built" else " pending"}" data-topics="{esc(" ".join(ch.get("topics") or []))}" data-status="{esc(st)}">'
                     f'<h2>{esc(ch["title"])}<span class="status">{esc(st.upper())}</span></h2>'
                     f'<p class="sub">Last observation: {esc(last)}. Tier: {esc(ch.get("tier") or "")}.</p>{inner}</section>')
    topics = sorted({t for ch in listing for t in (ch.get("topics") or [])})
    filters = ('<div class="library-filters"><select id="ft" aria-label="Filter by topic"><option value="">All topics</option>'
               + "".join(f"<option>{esc(t)}</option>" for t in topics)
               + '</select><select id="fs" aria-label="Filter by status"><option value="">All statuses</option><option>built</option><option>pending</option><option>held</option></select></div>')
    body = (f"<h1>Chart library</h1><p class='dateline'>Every registered jobs chart and its status in build {esc(meta['build_id'])}.</p>{filters}"
            + "\n".join(cards) + f'<script id="specs" type="application/json">{_json(specs)}</script>')
    js = MOUNT_JS + ('<script>(function(){function f(){var t=document.getElementById("ft").value,s=document.getElementById("fs").value;'
                     'document.querySelectorAll(".chart-card").forEach(function(c){var ok=(!t||c.dataset.topics.split(" ").indexOf(t)>-1)&&(!s||c.dataset.status===s);c.style.display=ok?"":"none"})}'
                     'document.getElementById("ft").onchange=f;document.getElementById("fs").onchange=f})()</script>')
    footer = f"Data: BLS. Build <code>{esc(meta['build_id'])}</code> (reference {esc(meta['reference_month'])})."
    return _shell(title="Chart library", body=body, ver=ver, mode=mode, home_href=home_href, nav_index="index.html", nav_library="library.html",
                  footer=footer, scripts=js)


def relhome(out_dir: Path) -> str:
    return os.path.relpath(ROOT / "index.html", out_dir).replace(os.sep, "/")
