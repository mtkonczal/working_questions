"""Frozen editions and the site-level indexes.

An EDITION is one published month of a release page. It is frozen under content/releases/<slug>/<YYYY-MM>/:
  story.md          exact published text
  png-titles.json   PNG title overrides in force at publication
  edition.json      the status record (reference month, run and build ids, first and last published times, story revision, ...)
  headlines.yml     the edition file the adapter used, when it used one
  build/            the build's manifest.json and charts/ plus a fresh SHA256SUMS over exactly those copied files
The site no longer depends on collections/*/work/builds/ or data/runs/: chart data, specs, manifest, story and headlines are regenerated
from this folder (service.rebuild_site). It is NOT self-contained, though. Rebuilding also reads, from the working tree: the CURRENT collections/<name>/charts/*.yml (seq, section, title_neutral and, for jobs, the series and seasonal fields that jobs_credit turns into the caption), the CURRENT collections/<name>/config.yml library labels, collections/jobs/R/hooks.R, and public/site/ and assemble.py for markup and assets.
Editing any of those changes an older edition the next time the site is rebuilt. Readers see public/releases/<slug>/<YYYY-MM>/, a directory of editions at public/releases/<slug>/ and
public/releases/index.json. Nothing here reads the clock: published times come from the record.
"""
import hashlib
import json
import os
import re
import shutil
from pathlib import Path

MONTH_RE = re.compile(r"^\d{4}-\d{2}$")
ROUTE_SLUG_RE = re.compile(r"^releases/([a-z0-9][a-z0-9-]*)$")


def release_slug(page) -> str | None:
    m = ROUTE_SLUG_RE.match(page.route)
    return m.group(1) if m else None


def editions_dir(page, content_root: Path | None = None) -> Path:
    """Folder holding the frozen month folders: content/releases/<slug>/ (or the same path under another content root)."""
    slug = release_slug(page)
    return (content_root / "releases" / slug) if content_root else page.story_path.parent


def months(ed_dir: Path) -> list:
    """Frozen months, oldest first. A month counts only if its edition.json exists."""
    if not ed_dir.is_dir():
        return []
    return sorted(d.name for d in ed_dir.iterdir() if d.is_dir() and MONTH_RE.match(d.name) and (d / "edition.json").is_file())


def neighbors(known: list, month: str) -> dict:
    """Previous and next edition relative to `month`, as page-relative links (a page lives at .../<YYYY-MM>/index.html)."""
    prev = [m for m in known if m < month]
    nxt = [m for m in known if m > month]
    nav = {"all": "../index.html"}                      # the directory of editions
    if prev: nav["prev"] = (prev[-1], f"../{prev[-1]}/index.html")
    if nxt: nav["next"] = (nxt[0], f"../{nxt[0]}/index.html")
    return nav


def _sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def write_sums(build_dir: Path) -> None:
    """SHA256SUMS over exactly the files in build_dir (manifest.json and charts/**), '<sha256> <relative path>' per line."""
    files = sorted(p for p in build_dir.rglob("*") if p.is_file() and p.name != "SHA256SUMS")
    (build_dir / "SHA256SUMS").write_text("".join(f"{_sha256(p)} {p.relative_to(build_dir).as_posix()}\n" for p in files))


def copy_tree(src: Path, dst: Path) -> None:
    """Copy file contents only. Source builds are read-only on disk; the copies must not inherit that (copytree would copy the modes)."""
    for d, _, files in os.walk(src):
        target = dst / Path(d).relative_to(src); target.mkdir(parents=True, exist_ok=True)
        for f in files:
            shutil.copyfile(Path(d) / f, target / f)


def stage_frozen(dest: Path, *, text: str, png_titles: dict, record: dict, source_build_dir: Path, headlines: Path | None) -> Path:
    """Write a complete frozen edition into `dest` (which must not exist). Copies, never moves: the source build is untouched."""
    dest.mkdir(parents=True)
    (dest / "story.md").write_text(text)
    (dest / "png-titles.json").write_text(json.dumps(png_titles or {}, indent=2, ensure_ascii=False) + "\n")
    (dest / "edition.json").write_text(json.dumps(record, indent=2, ensure_ascii=False) + "\n")
    if headlines is not None and Path(headlines).is_file():
        shutil.copyfile(headlines, dest / "headlines.yml")
    build = dest / "build"; build.mkdir()
    shutil.copyfile(source_build_dir / "manifest.json", build / "manifest.json")
    copy_tree(source_build_dir / "charts", build / "charts")
    write_sums(build)
    return dest


def place_frozen(staged: Path, final: Path) -> None:
    """Replace ONE month folder. Other months are never touched."""
    final.parent.mkdir(parents=True, exist_ok=True)
    tmp = final.with_name(f".{final.name}.tmp"); old = final.with_name(f".{final.name}.old")
    shutil.rmtree(tmp, ignore_errors=True); shutil.rmtree(old, ignore_errors=True)
    copy_tree(staged, tmp)
    if final.exists():
        os.replace(final, old)
    os.replace(tmp, final)
    shutil.rmtree(old, ignore_errors=True)


def read_json(p: Path):
    try:
        return json.loads(p.read_text())
    except Exception:
        return None


def _atomic_write(path: Path, text: str) -> None:
    tmp = path.with_name(f".{path.name}.tmp"); tmp.write_text(text); os.replace(tmp, path)


def refresh_indexes(public_root: Path, titles: dict | None = None, library_titles: dict | None = None) -> dict:
    """Rewrite public/releases/index.json and each release's directory page public/releases/<slug>/index.html (every published edition,
    newest first) for every release that has a published month. `titles` maps slug -> page title; a slug not named keeps the title already in
    index.json, and when `titles` is given only the named slugs get their directory page rewritten. Dates come from each status.json."""
    from .assemble import build_directory
    rel = public_root / "releases"
    old = (read_json(rel / "index.json") or {}).get("collections", {})
    out = {}
    for d in sorted(p for p in rel.iterdir() if p.is_dir()) if rel.is_dir() else []:
        published = sorted(m.name for m in d.iterdir() if m.is_dir() and MONTH_RE.match(m.name) and (m / "status.json").is_file())
        if not published:
            continue
        latest = published[-1]
        status = read_json(d / latest / "status.json") or {}
        out[d.name] = {"title": (titles or {}).get(d.name) or old.get(d.name, {}).get("title") or d.name,
                       "latest": latest, "last_published_at": status.get("published_at"), "months": list(reversed(published))}
        if titles is None or d.name in titles:
            rows = [{"month": m, "published_at": (read_json(d / m / "status.json") or {}).get("published_at"), "library": (d / m / "library.html").is_file()} for m in reversed(published)]
            ver = status.get("assets")        # the asset directory the newest edition uses, so prune_assets keeps it
            _atomic_write(d / "index.html", build_directory(out[d.name]["title"], rows, asset_href=f"../../assets/{ver}", home_href="../../index.html",
                                                            library_label=(library_titles or {}).get(d.name, "All graphics")))
    if out or rel.is_dir():
        rel.mkdir(parents=True, exist_ok=True)
        _atomic_write(rel / "index.json", json.dumps({"collections": out}, indent=2, ensure_ascii=False) + "\n")
    return out


def prune_assets(public_root: Path) -> list:
    """Delete public/assets/<hash>/ folders that no published page references. Only rebuild-site calls this."""
    assets = public_root / "assets"
    if not assets.is_dir():
        return []
    used = set()
    for f in (public_root / "releases").rglob("*.html") if (public_root / "releases").is_dir() else []:
        used.update(re.findall(r"assets/([0-9a-f]{10})/", f.read_text()))
    gone = []
    for d in assets.iterdir():
        if d.is_dir() and re.fullmatch(r"[0-9a-f]{10}", d.name) and d.name not in used:
            shutil.rmtree(d); gone.append(d.name)
    return gone
