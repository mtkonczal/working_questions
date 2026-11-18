#!/usr/bin/env python3
"""Screenshot every state of one or more labor-flows hub mockups and fail loudly on errors.

Usage (from repo root):
    python3 docs/mockups/labor-flows-hub/shoot.py 01-orbit.html [02-metro.html ...]
    python3 docs/mockups/labor-flows-hub/shoot.py --all

States are reached through the URL hash contract every mockup implements:
    #            release overview
    #node=E|U|N  a circle selected
    #edge=EU|UN|EN  a connection selected
Screenshots land in tmp/labor-flows-hub/shots/<file-stem>/.
"""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / "tmp" / "labor-flows-hub" / "shots"
STATES = ["", "node=E", "node=U", "node=N", "edge=EU", "edge=UN", "edge=EN"]

files = sorted(p.name for p in HERE.glob("[0-9][0-9]-*.html")) if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("--")]
failures = []
with sync_playwright() as p:
    b = p.chromium.launch(executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless=True,
                          args=["--no-sandbox", "--allow-file-access-from-files"])
    for f in files:
        d = OUT / Path(f).stem
        d.mkdir(parents=True, exist_ok=True)
        for vw, vh, tag, states in ((1440, 900, "desk", STATES), (390, 844, "mobile", ["", "node=U", "edge=EU"])):
            page = b.new_page(viewport={"width": vw, "height": vh}, device_scale_factor=1)
            errs = []
            page.on("pageerror", lambda e: errs.append(str(e)))
            page.on("console", lambda m: errs.append("console: " + m.text) if m.type == "error" else None)
            for st in states:
                url = (HERE / f).as_uri() + ("#" + st if st else "")
                page.goto("about:blank"); page.goto(url)
                page.wait_for_timeout(1400)
                page.evaluate("document.fonts.ready")
                name = f"{tag}-{st.replace('=', '-') or 'overview'}.png"
                page.screenshot(path=str(d / name), full_page=False)
                if page.evaluate("document.documentElement.scrollWidth > innerWidth + 1"):
                    failures.append(f"{f} {tag} {st or 'overview'}: horizontal overflow")
            if errs:
                failures.append(f"{f} {tag}: " + " | ".join(errs[:5]))
            page.close()
        # Click test: first element with data-hub-target, then Escape returns to overview.
        page = b.new_page(viewport={"width": 1440, "height": 900})
        page.goto((HERE / f).as_uri()); page.wait_for_timeout(800)
        for tgt in ("node-U", "edge-EU"):
            loc = page.locator(f'[data-hub-target="{tgt}"]').first
            if loc.count() == 0:
                failures.append(f"{f}: no clickable element with data-hub-target=\"{tgt}\""); continue
            loc.click(force=True); page.wait_for_timeout(500)
            h = page.evaluate("location.hash")
            if tgt.replace("-", "=") not in h:
                failures.append(f"{f}: clicking {tgt} set hash {h!r}")
            page.keyboard.press("Escape"); page.wait_for_timeout(400)
            if page.evaluate("location.hash") not in ("", "#"):
                failures.append(f"{f}: Escape did not return to overview")
        page.close()
        print("shot", f, "->", d)
    b.close()
if failures:
    print("\nFAILURES:"); [print(" -", x) for x in failures]; sys.exit(1)
print("all checks passed")
