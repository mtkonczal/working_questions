"""Credentials, the published-asset check and `python3 -m editor status`. Releases themselves run through scripts/release.sh."""
from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSET_REF_RE = re.compile(r"assets/([0-9a-f]{10})/")

COLLECTIONS = {
    "jobs": {"needs": ["BLS_KEY"], "frequency": "monthly", "lab": "labor-market", "wageprices": False, "labormarket": True, "aieffects": True},
    "cpi": {"needs": ["BLS_CONTACT_EMAIL"], "frequency": "monthly", "lab": "inflation-distribution", "wageprices": True, "labormarket": True, "aieffects": False},
    "pce": {"needs": [], "frequency": "monthly", "lab": "inflation-distribution", "wageprices": True, "labormarket": False, "aieffects": False},
    "jolts": {"needs": ["BLS_KEY"], "frequency": "monthly", "lab": None, "wageprices": False, "labormarket": False, "aieffects": False},
    "gdp": {"needs": [], "frequency": "quarterly", "lab": None, "wageprices": False, "labormarket": False, "aieffects": False},
    "eci": {"needs": ["BLS_KEY"], "frequency": "quarterly", "lab": None, "wageprices": True, "labormarket": True, "aieffects": False},
}


def _parse_env_file(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    try:
        if not path.is_file():
            return out
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return out
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip().strip('"').strip("'")
        if k and v:
            out[k] = v
    return out


def load_env(root: Path = ROOT) -> dict[str, str]:
    """Merge `~/.Renviron`, `<repo>/.env`, and current os.environ (os.environ wins)."""
    env = {}
    env.update(_parse_env_file(Path.home() / ".Renviron"))
    env.update(_parse_env_file(root / ".env"))
    env.update(os.environ)
    return env


def _missing_asset_refs(public: Path) -> list[str]:
    out: list[str] = []
    if not public.is_dir():
        return out
    for f in sorted(public.rglob("*.html")):
        if "assets" in f.relative_to(public).parts[:1]:
            continue
        for h in sorted(set(ASSET_REF_RE.findall(f.read_text(encoding="utf-8", errors="ignore")))):
            if not (public / "assets" / h).is_dir():
                out.append(f"{f.relative_to(public)} -> assets/{h}/")
    return out


def print_status() -> int:
    from . import registry, service
    env = load_env()
    pages, _ = registry.load()
    rel_idx_path = ROOT / "public" / "releases" / "index.json"
    rel_idx = json.loads(rel_idx_path.read_text()) if rel_idx_path.is_file() else {"collections": {}}
    colls = rel_idx.get("collections", {})

    print("Working Macro — Release Status")
    print("Credentials:", ", ".join(f"{k}={'set' if env.get(k) else 'MISSING'}" for k in ("BLS_KEY", "BLS_CONTACT_EMAIL", "IPUMS_API_KEY")))
    print()
    print(f"{'Collection':13} {'Published':12} {'Local latest':14} {'Needs':20}")
    print("-" * 63)
    status_items = [
        *COLLECTIONS.items(),
        ("productivity", {"needs": ["BLS_KEY"]}),
        ("ipums", {"needs": ["IPUMS_API_KEY", "BLS_KEY"]}),
    ]
    for name, cfg in status_items:
        pub = (colls.get(name) or {}).get("latest") or "none"
        latest_file = ROOT / "collections" / name / "work" / "latest.txt"
        loc = "-"
        if latest_file.is_file():
            m = re.search(r"(?:ref|reference_month)=(\d{4}-\d{2})", latest_file.read_text())
            if m:
                loc = m.group(1)
        needs = ", ".join(cfg["needs"]) or "(public)"
        print(f"{name:13} {pub:12} {loc:14} {needs:20}")

    stale = service.stale_questions(pages)
    print()
    if stale:
        print(f"Stale questions ({len(stale)}): {', '.join(stale)}")
        print("  Run: python3 -m editor questions refresh --all-stale")
    else:
        print("Questions: all published questions match their newest local builds.")
    return 0
