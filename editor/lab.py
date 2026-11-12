"""Data Visualization Lab: hand-written interactive pieces, each its own page.

Source (edited by hand):  content/lab/<slug>/
    lab.yml         title, description, status (published | draft), thumbnail, data binding
    index.html      the page, with tokens {{title}} {{description}} {{assets}} {{vendor}} and data placeholders <!--lab-data:FILE-->
    piece.js, piece.css
    data/           static inputs plus PROVENANCE.md
Published:          public/lab/<slug>/<YYYY-MM-DD>/   (frozen; a second publish on the same day replaces that day's folder)
                    public/lab/<slug>/index.html      redirect to the newest version
                    public/lab/index.html             the picker: every published piece, newest first
Only the `static` data mode exists. `frozen` and `tracking` (data copied from a collection's newest validated build) are specified in
docs/QUESTIONS_LAB_PLAN.md but deliberately not built yet; lab.yml naming either is refused with that message.

Pages reference the site-level public/assets/<hash>/theme.css (the same copy question pages use) and the vendored d3/Plot in public/site/vendor/.
A published version's CONTENT is frozen (piece.js, piece.css, data, thumbnail); its STYLING follows the site: rebuild() repoints the page at the current
assets hash, so a later theme change reaches old versions too. Nothing in this module reads the clock: the caller passes
the date and the publish time, so tests and rebuilds stay deterministic.
"""
import hashlib
import html
import json
import os
import re
import shutil
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
STATUSES = ("published", "draft")
REQUIRED = ("lab.yml", "index.html", "piece.js", "piece.css")
PLACEHOLDER_RE = re.compile(r"<!--lab-data:([A-Za-z0-9_.-]+)-->")
VENDOR_PATH = "../../../site/vendor"


class LabError(Exception):
    pass


def source_dir(slug: str, content_root: Path | None = None) -> Path:
    return (content_root or ROOT / "content") / "lab" / slug


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def load_piece(slug: str, content_root: Path | None = None) -> dict:
    """Validated lab.yml plus the source folder. Raises LabError with the reason."""
    if not SLUG_RE.match(slug): raise LabError(f"bad piece slug {slug!r}")
    src = source_dir(slug, content_root)
    if not src.is_dir(): raise LabError(f"no Lab piece {slug!r}: {src} does not exist")
    for name in REQUIRED:
        if not (src / name).is_file(): raise LabError(f"{slug}: missing {name}")
    cfg = yaml.safe_load((src / "lab.yml").read_text()) or {}
    title, desc = str(cfg.get("title") or "").strip(), str(cfg.get("description") or "").strip()
    if not title: raise LabError(f"{slug}: lab.yml needs a title")
    if not desc: raise LabError(f"{slug}: lab.yml needs a one-line description")
    if re.search(r"tracker", " ".join([slug, title, desc]), re.I): raise LabError(f"{slug}: a Lab piece is never called a 'tracker' (slug, title or description)")
    status = cfg.get("status", "published")
    if status not in STATUSES: raise LabError(f"{slug}: status must be one of {', '.join(STATUSES)}")
    data = cfg.get("data") or {}
    mode = data.get("mode")
    if mode in ("frozen", "tracking"):
        raise LabError(f"{slug}: data mode {mode!r} is not built yet (see docs/QUESTIONS_LAB_PLAN.md, Architecture D). Only 'static' works.")
    if mode != "static": raise LabError(f"{slug}: data.mode must be 'static', not {mode!r}")
    files = data.get("files") or []
    if not files: raise LabError(f"{slug}: a static piece lists its data files under data.files")
    for f in files:
        if "/" in str(f) or str(f).startswith("."): raise LabError(f"{slug}: data file {f!r} must be a plain file name under data/")
        if not (src / "data" / f).is_file(): raise LabError(f"{slug}: data file {f!r} not found under data/")
    if not (src / "data" / "PROVENANCE.md").is_file(): raise LabError(f"{slug}: a static piece needs data/PROVENANCE.md")
    thumb = cfg.get("thumbnail")
    if thumb and not (src / str(thumb)).is_file(): raise LabError(f"{slug}: thumbnail {thumb!r} not found")
    return {"slug": slug, "src": src, "title": title, "description": desc, "status": status, "mode": mode, "files": [str(f) for f in files], "thumbnail": str(thumb) if thumb else None}


def _atomic(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp"); tmp.write_text(text); os.replace(tmp, path)


def render_page(piece: dict, assets_ver: str) -> str:
    """index.html with its tokens and data placeholders filled. The data is inlined so the page works from disk (no fetch)."""
    text = (piece["src"] / "index.html").read_text()
    for token, value in (("{{title}}", html.escape(piece["title"])), ("{{description}}", html.escape(piece["description"], quote=True)),
                         ("{{assets}}", f"../../../assets/{assets_ver}"), ("{{vendor}}", VENDOR_PATH)):
        text = text.replace(token, value)
    def inline(m):
        name = m.group(1)
        if name not in piece["files"]: raise LabError(f"{piece['slug']}: index.html inlines {name!r}, which is not listed under data.files")
        body = (piece["src"] / "data" / name).read_text(encoding="utf-8")
        if "</" in body: raise LabError(f"{piece['slug']}: {name} contains '</' and cannot be inlined in a script tag")
        return body
    text = PLACEHOLDER_RE.sub(inline, text)
    left = re.findall(r"\{\{[a-z]+\}\}", text)
    if left: raise LabError(f"{piece['slug']}: index.html still has tokens {sorted(set(left))}")
    return text


def publish(slug: str, date: str, published_at: str, public_root: Path | None = None, content_root: Path | None = None) -> dict:
    """Write public/lab/<slug>/<date>/, the bare-URL redirect and the picker. Returns the version record."""
    from . import assemble
    public_root = public_root or ROOT / "public"
    if not DATE_RE.match(date): raise LabError(f"date must be YYYY-MM-DD, not {date!r}")
    piece = load_piece(slug, content_root)
    if piece["status"] != "published": raise LabError(f"{slug}: status is {piece['status']!r}; set it to 'published' in lab.yml to publish")
    ver = assemble.copy_assets(public_root, shared=True)            # public/assets/<hash>/ (a no-op when it already exists)
    page = render_page(piece, ver)
    base = public_root / "lab" / slug
    final, staging = base / date, base / f".{date}.tmp"
    shutil.rmtree(staging, ignore_errors=True); (staging / "data").mkdir(parents=True)
    (staging / "index.html").write_text(page)
    for name in ("piece.js", "piece.css"): shutil.copyfile(piece["src"] / name, staging / name)
    for name in piece["files"] + ["PROVENANCE.md"]: shutil.copyfile(piece["src"] / "data" / name, staging / "data" / name)
    if piece["thumbnail"]: shutil.copyfile(piece["src"] / piece["thumbnail"], staging / "thumb.png")
    record = {"slug": slug, "title": piece["title"], "description": piece["description"], "date": date, "published_at": published_at, "data_mode": piece["mode"],
              "thumbnail": "thumb.png" if piece["thumbnail"] else None, "assets": ver,
              "data": {n: sha256(staging / "data" / n) for n in piece["files"]}}
    (staging / "lab.json").write_text(json.dumps(record, indent=2) + "\n")
    shutil.rmtree(final, ignore_errors=True); os.replace(staging, final)
    write_index(public_root)
    return record


ASSET_REF = re.compile(r"assets/[0-9a-f]{10}/")


def rebuild(public_root: Path) -> list:
    """Repoint every published Lab version's page at the current site-level public/assets/<hash>/ (the one rebuild-site keeps), then rewrite the redirects and picker.
    Only the shared theme path changes: a version's piece, data and thumbnail are never touched, so a published version's content stays frozen while its styling follows the site
    (the page is repointed at the current shared assets, because rebuild-site deletes the assets no page references). A public root without a lab folder is left alone. Returns the versions repointed."""
    from . import assemble
    labdir = public_root / "lab"
    if not labdir.is_dir(): return []
    ver = assemble.copy_assets(public_root, shared=True)
    done = []
    for d in sorted(p for p in labdir.iterdir() if p.is_dir()):
        for v in versions(d):
            page = d / v / "index.html"; text = page.read_text(); new = ASSET_REF.sub(f"assets/{ver}/", text)
            if new != text:
                _atomic(page, new)
                rec = json.loads((d / v / "lab.json").read_text()); rec["assets"] = ver; _atomic(d / v / "lab.json", json.dumps(rec, indent=2) + "\n")
                done.append(f"{d.name}/{v}")
    write_index(public_root)
    return done


def versions(slug_dir: Path) -> list:
    """Published version dates of one piece, newest first (a version counts when its lab.json exists)."""
    return sorted((d.name for d in slug_dir.iterdir() if d.is_dir() and DATE_RE.match(d.name) and (d / "lab.json").is_file()), reverse=True) if slug_dir.is_dir() else []


def published_pieces(public_root: Path) -> list:
    """The newest version record of every published piece, newest first (ties by title)."""
    out = []
    lab = public_root / "lab"
    for d in sorted(p for p in lab.iterdir() if p.is_dir()) if lab.is_dir() else []:
        vs = versions(d)
        if vs:
            rec = json.loads((d / vs[0] / "lab.json").read_text())
            out.append({**rec, "versions": vs})
    return sorted(out, key=lambda r: (r["published_at"] or r["date"], r["title"]), reverse=True)


def _redirect(latest: str) -> str:
    return ('<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            f'<title>Latest version</title><meta http-equiv="refresh" content="0; url={latest}/index.html"></head>'
            f'<body><p><a href="{latest}/index.html">Latest version: {latest}</a></p></body></html>\n')


def picker_html(pieces: list) -> str:
    esc = html.escape
    cards = []
    for p in pieces:
        href = f'{esc(p["slug"])}/index.html'
        thumb = (f'<img src="{esc(p["slug"])}/{esc(p["date"])}/{esc(p["thumbnail"])}" alt="" width="320" height="200" loading="lazy">' if p.get("thumbnail")
                 else '<span class="no-thumb" aria-hidden="true"></span>')
        cards.append(f'<li class="piece-card"><a href="{href}">{thumb}<span class="piece-title">{esc(p["title"])}</span></a>'
                     f'<p>{esc(p["description"])}</p><p class="meta">Published {esc(p["date"])}</p></li>')
    body = f'<ul class="piece-list">{"".join(cards)}</ul>' if cards else "<p>No pieces published yet.</p>"
    return ('<!doctype html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            '<title>Data Visualization Lab</title><link rel="stylesheet" href="../site/theme.css"><link rel="stylesheet" href="../site/lab.css"></head>\n'
            '<body><main class="wrap lab-index"><p class="back"><a href="../index.html">Working Questions</a></p><h1>Data Visualization Lab</h1>'
            '<p class="lede">Interactive pieces: things to press, toggle and explore. Each one is its own page.</p>'
            f'{body}</main></body></html>\n')


def write_index(public_root: Path) -> list:
    """Rewrite each piece's bare-URL redirect and the picker. Returns the pieces listed."""
    pieces = published_pieces(public_root)
    for p in pieces:
        _atomic(public_root / "lab" / p["slug"] / "index.html", _redirect(p["versions"][0]))
    _atomic(public_root / "lab" / "index.html", picker_html(pieces))
    return pieces
