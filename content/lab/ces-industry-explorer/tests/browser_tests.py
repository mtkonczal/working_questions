#!/usr/bin/env python3
"""Playwright behavioral tests for CES Industry Explorer cross-level Pick mode,
NAICS overlap handling, Hide background, URL round-trip, and CSV export.

Usage:
  python3 content/lab/ces-industry-explorer/tests/browser_tests.py
"""
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[4]
PAGE_URL = f"file://{ROOT}/public/lab/ces-industry-explorer/index.html"


def assert_eq(cond, msg):
    if not cond:
        raise AssertionError(f"FAIL: {msg}")
    print(f"PASS: {msg}")


def run():
    with sync_playwright() as p:
        browser = p.chromium.launch()
        ctx = browser.new_context(viewport={"width": 1280, "height": 900}, accept_downloads=True)
        page = ctx.new_page()
        errs = []
        page.on("pageerror", lambda e: errs.append(str(e)))

        # 1. Start on 4-digit tab, switch to Pick mode, search & pick 54143 (Graphic design services)
        page.goto(f"{PAGE_URL}?lvl=diff&hl=pick")
        page.wait_for_selector("#pick-search")
        assert_eq(page.is_disabled("#pick-hide-bg"), "Hide background is disabled when no picks exist")

        page.fill("#pick-search", "54143")
        page.wait_for_selector("#pick-suggest button")
        first_txt = page.text_content("#pick-suggest button:first-child")
        assert_eq("Graphic design services" in first_txt and "54143 · 5-digit" in first_txt,
                  f"Search '54143' ranks Graphic design first with NAICS-digit tag (got: {first_txt})")
        page.click("#pick-suggest button:first-child")

        assert_eq(page.text_content("#ins-name") == "Graphic design services",
                  "Inspector shows Graphic design services immediately after pick")

        # 2. Switch across all 4 tabs and verify dot, token, inspector persist
        for lvl in ["2", "3d", "leaf", "diff"]:
            page.click(f'#level-seg button[data-lvl="{lvl}"]')
            assert_eq(page.text_content("#ins-name") == "Graphic design services",
                      f"Inspector persists on Graphic design across lvl={lvl}")
            toks = page.text_content("#pick-tokens")
            assert_eq("Graphic design services" in toks, f"Pick token persists across lvl={lvl}")
            stat = page.text_content("#pick-bar-stat")
            assert_eq("vs " not in stat, f"Drops 'vs rest' when off-tab pick active on lvl={lvl}: {stat}")

        # 3. Click Inspector date-range button (2Y) and verify Inspector does not clobber off-tab pick
        page.click("#jobs-drawer-toggle")
        page.click('#jobs-range-group button[data-range="24"]')
        assert_eq(page.text_content("#ins-name") == "Graphic design services",
                  "Inspector stays on off-tab Graphic design after clicking 2Y date range")

        # 4. CSV export contains Graphic design with naics_level=5-digit and in_active_tab=0
        with page.expect_download() as dl_info:
            page.click("#dl-scatter-csv")
        csv_text = Path(dl_info.value.path()).read_text()
        assert_eq('"naics_level"' in csv_text or "naics_level,in_active_tab" in csv_text,
                  "CSV header includes naics_level and in_active_tab")
        gd_lines = [ln for ln in csv_text.splitlines() if ln.startswith("60541430,")]
        assert_eq(len(gd_lines) == 1 and '"5-digit",0,' in gd_lines[0],
                  f"CSV includes off-tab Graphic design row with naics_level=5-digit, in_active_tab=0 ({gd_lines})")

        # 5. Overlap check: pick 5416 + 54161 -> must OMIT worker total
        page.click("#pick-clear-btn")
        for q in ["60541600", "54161"]:
            pass
        page.fill("#pick-search", "5416")
        page.wait_for_selector("#pick-suggest button")
        # Pick 5416 (exact NAICS match first)
        page.click("#pick-suggest button:first-child")
        page.fill("#pick-search", "54161")
        page.wait_for_selector("#pick-suggest button")
        page.click("#pick-suggest button:first-child")
        ov_stat = page.text_content("#pick-bar-stat")
        assert_eq("2 highlighted" in ov_stat and "workers" not in ov_stat,
                  f"Overlapping 5416 + 54161 omits worker total ({ov_stat})")

        # 6. Non-overlapping '-' aggregates: Retail (42000000) + Transportation (43000000) -> MUST show worker total
        page.click("#pick-clear-btn")
        page.fill("#pick-search", "Retail trade")
        page.wait_for_selector("#pick-suggest button")
        page.click("#pick-suggest button:first-child")
        page.fill("#pick-search", "Transportation and warehousing")
        page.wait_for_selector("#pick-suggest button")
        page.click("#pick-suggest button:first-child")
        rt_stat = page.text_content("#pick-bar-stat")
        assert_eq("2 highlighted" in rt_stat and "workers" in rt_stat,
                  f"Non-overlapping Retail + Transportation shows worker total ({rt_stat})")

        # 7. Hide background: rescales, drops 'Other industries', sets bg=0 in URL, exports picks-only CSV
        page.check("#pick-hide-bg")
        leg = page.text_content("#color-legend")
        assert_eq("Other industries" not in leg, f"Hide background removes 'Other industries' from legend ({leg})")
        assert_eq("bg=0" in page.url, f"Hide background persists bg=0 in URL ({page.url})")
        n_circles = page.locator("#scatter-svg circle").count()
        assert_eq(n_circles == 2, f"Hide background plots only the 2 picked circles (got {n_circles})")
        with page.expect_download() as dl2_info:
            page.click("#dl-scatter-csv")
        csv2_lines = Path(dl2_info.value.path()).read_text().strip().splitlines()
        assert_eq(len(csv2_lines) == 3, f"Hide background CSV exports header + 2 picked rows only (got {len(csv2_lines)} lines)")

        # 8. Reload saved URL, click a picked dot, and verify it inspects instead of disappearing
        saved_url = page.url
        page.goto(saved_url)
        page.wait_for_selector("#pick-hide-bg")
        assert_eq(page.is_checked("#pick-hide-bg"), "Reload preserves Hide background checked")
        assert_eq(page.locator("#scatter-svg circle").count() == 2, "Reload preserves 2 isolated circles")
        page.locator("#scatter-svg circle").first.click()
        assert_eq(page.locator("#scatter-svg circle").count() == 2,
                  "Clicking a picked dot in Hide background mode inspects it instead of removing it")

        # 9. Clear all -> Hide background disables and background dots reappear (no blank chart)
        page.click("#pick-clear-btn")
        assert_eq(page.is_disabled("#pick-hide-bg"), "Clear all disables Hide background")
        assert_eq(page.locator("#scatter-svg circle").count() > 50, "Clear all restores scatter dots (no blank chart)")

        # 10. Unknown URL ?picks= codes silently dropped
        page.goto(f"{PAGE_URL}?lvl=leaf&hl=pick&picks=60541430,99999999")
        page.wait_for_selector("#pick-bar-stat")
        assert_eq("1 highlighted" in page.text_content("#pick-bar-stat"),
                  "Unknown URL pick code 99999999 silently dropped")

        # 11. PNG popover lets user edit both Chart title and Subtitle
        page.click("#dl-scatter-png")
        page.wait_for_selector(".fig-title-pop:not([hidden])")
        inputs = page.locator(".fig-title-pop:not([hidden]) input.fig-pop-input")
        assert_eq(inputs.count() == 2, f"PNG popover has both title and subtitle inputs (got {inputs.count()})")
        inputs.nth(1).fill("Custom Substack subtitle for testing.")
        with page.expect_download() as dl_png:
            page.click(".fig-title-pop:not([hidden]) .fig-pop-submit")
        last_exp = page.evaluate("() => window.MacroDeskPng && window.MacroDeskPng._lastExport")
        assert_eq(dl_png.value.suggested_filename.endswith(".png") and last_exp is not None,
                  "PNG download succeeds with custom subtitle")

        assert_eq(len(errs) == 0, f"Zero console/page errors (got {errs})")
        browser.close()
    print("\nALL BROWSER TESTS PASSED.")


if __name__ == "__main__":
    run()
