"""Page registry (editor/pages.yml). Validates ids, routes and paths so the service can only touch registered pages."""
import re
from dataclasses import dataclass
from pathlib import Path

import yaml

from . import frontmatter

ROOT = Path(__file__).resolve().parent.parent
ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
FREQUENCIES = ("monthly", "quarterly")
ROUTE_RE = re.compile(r"^(releases|questions)/[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$")


@dataclass(frozen=True)
class Page:
    id: str
    title: str
    kind: str
    route: str
    story: str
    collections: tuple
    root: Path = ROOT
    library_title: str = "All graphics"       # heading and link text of the page's chartbook (pages.yml: library_title)
    heading: str | None = None                # optional per-edition H1 template with {period} (pages.yml: heading); None => title
    frequency: str = "monthly"                # "monthly" (default) or "quarterly": how the homepage and calendar label the latest edition (pages.yml: frequency)
    evolving: bool = False                    # one standing writeup, updated at every release instead of rewritten (pages.yml: evolving); see service.publish_text

    @property
    def story_path(self) -> Path:
        return self.root / self.story

    @property
    def out_dir(self) -> Path:
        return self.root / "public" / self.route


def _under(path: Path, base: Path) -> bool:
    try:
        path.resolve().relative_to(base.resolve()); return True
    except ValueError:
        return False


def load(path: Path | None = None, root: Path = ROOT):
    cfg = yaml.safe_load((path or ROOT / "editor" / "pages.yml").read_text())
    collections = dict(cfg.get("collections") or {})
    pages, ids, routes = {}, set(), set()
    for p in cfg.get("pages") or []:
        pid, route = p["id"], p["route"].strip("/")
        if not ID_RE.match(pid): raise ValueError(f"bad page id {pid!r}")
        if not ROUTE_RE.match(route): raise ValueError(f"page {pid}: route must be releases/<slug> or questions/<slug>")
        if pid in ids or route in routes: raise ValueError(f"duplicate page id or route: {pid} / {route}")
        story = root / p["story"]
        if not _under(story, root / "content"): raise ValueError(f"page {pid}: story must live under content/")
        for c in p["collections"]:
            if c not in collections: raise ValueError(f"page {pid}: unknown collection {c!r}")
        frequency = p.get("frequency", "monthly")
        if frequency not in FREQUENCIES: raise ValueError(f"page {pid}: frequency must be one of {', '.join(FREQUENCIES)}, not {frequency!r}")
        ids.add(pid); routes.add(route)
        title = p.get("title")
        if p["kind"] == "question":              # a question's title lives in its story front matter (pages.yml title is only a fallback)
            title = frontmatter.read(story).get("title") or title
        if not str(title or "").strip(): raise ValueError(f"page {pid}: no title (pages.yml title, or title: in the story front matter)")
        pages[pid] = Page(pid, str(title).strip(), p["kind"], route, p["story"], tuple(p["collections"]), root, p.get("library_title", "All graphics"), frequency=frequency, heading=p.get("heading"), evolving=bool(p.get("evolving", False)))
    return pages, collections
