"""Smoke test for the published inflation-distribution page, opened from disk (file://) in real Chrome via Playwright.
Stages a temporary publication with the real publisher. Run from the repository root:
    python3 content/lab/inflation-distribution/tests/browser.test.py
"""
import sys, tempfile, unittest
from pathlib import Path
from playwright.sync_api import sync_playwright
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from editor import lab, thumbs


class PieceSmokeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory(); pub = Path(cls.tmp.name) / "public"; pub.mkdir(); (pub / "site").symlink_to(ROOT / "public/site", target_is_directory=True)
        lab.publish("inflation-distribution", "2026-11-14", "2026-11-14T12:00:00-05:00", public_root=pub)
        cls.root = pub / "lab/inflation-distribution"; cls.url = (cls.root / "index.html").as_uri()
        chrome = thumbs.chrome_path()
        if not chrome: raise RuntimeError("Chrome required (set CHROME_BIN)")
        cls.pw = sync_playwright().start()
        cls.browser = cls.pw.chromium.launch(executable_path=chrome, headless=True, args=["--no-sandbox", "--allow-file-access-from-files"])
    @classmethod
    def tearDownClass(cls): cls.browser.close(); cls.pw.stop(); cls.tmp.cleanup()

    def setUp(self):
        self.page = self.browser.new_page(viewport={"width": 1200, "height": 1400}); self.errors = []; self.remote = []
        self.page.on("pageerror", lambda e: self.errors.append(str(e)))
        self.page.on("console", lambda m: self.errors.append(m.text) if m.type == "error" else None)
        self.page.on("request", lambda r: self.remote.append(r.url) if r.url.startswith(("http:", "https:")) else None)
        self.page.goto(self.url); self.page.wait_for_selector("#hist rect.bar")
    def tearDown(self):
        self.assertEqual(self.errors, []); self.assertEqual(self.remote, []); self.page.close()

    def s1(self): return self.page.inner_text("#s1")
    def choose(self, sel, **kw): self.page.select_option(sel, **kw); self.page.wait_for_timeout(150)

    def test_published_layout_and_first_view(self):
        self.assertTrue((self.root / "index.html").is_file()); self.assertEqual([p.name for p in self.root.iterdir() if p.is_dir()], ["data"])   # no date folder
        self.assertIn("CPI through", self.page.inner_text("#vintage")); self.assertIn("PCE through", self.page.inner_text("#vintage"))
        self.assertIn("12-month change", self.s1()); self.assertRegex(self.s1(), r"\d+ items covering \d+\.\d percent")
        self.assertEqual(self.page.locator("#hist rect.bar").count(), 32)
        self.assertGreater(self.page.locator("#ts path").count(), 0); self.assertGreater(self.page.locator("#dens path").count(), 0)
        self.assertRegex(self.page.inner_text("#s2"), r"\d+ items \(\d+\.\d percent of the basket\) rose more than 3 percent")

    def test_each_control_changes_the_output(self):
        base, s2 = self.s1(), self.page.inner_text("#s2"); hist = self.page.locator("#hist").inner_html(); dens = self.page.locator("#dens").inner_html()
        self.choose("#measure", value="PCE"); self.assertTrue(self.s1().startswith("PCE")); self.assertNotEqual(self.s1(), base)
        self.choose("#window", value="1"); self.assertIn("1-month change, annualized", self.s1()); one = self.s1()
        self.choose("#month", index=3); self.assertNotEqual(self.s1(), one)
        self.assertNotEqual(self.page.locator("#hist").inner_html(), hist)
        self.choose("#measure", value="CPI"); self.choose("#window", value="12")
        before = self.page.locator("#hist").inner_html(); note = self.page.inner_text("#densnote")
        self.choose("#mode", value="count"); self.assertNotEqual(self.page.inner_text("#densnote"), note)
        self.assertNotEqual(self.page.locator("#hist").inner_html(), before); self.assertIn("each item counts once", self.page.inner_text("#densnote"))
        self.choose("#mode", value="spend"); self.assertIn("weighted sd", self.page.inner_text("#densnote"))
        t0 = self.page.inner_text("#s2"); self.page.fill("#thr", "5"); self.page.wait_for_timeout(150)
        self.assertNotEqual(self.page.inner_text("#s2"), t0); self.assertIn("5 percent", self.page.inner_text("#s2"))
        s1 = self.s1(); self.page.fill("#trim", "10"); self.page.wait_for_timeout(150)
        self.assertNotEqual(self.s1(), s1); self.assertIn("10% per tail", self.s1())
        self.assertEqual(self.page.locator("#hist path").count(), 0)
        self.choose("#cmp", label="2025-08")
        self.assertEqual(self.page.locator("#hist path").count(), 1); self.assertIn("Dashed outline", self.page.inner_text("#cmpnote"))

    def test_clicking_a_bar_lists_its_items(self):
        self.assertIn("Click a bar", self.page.inner_text("#items"))
        n = self.page.locator("#hist rect.bar").count(); counts = []
        for b in range(n):
            self.page.locator("#hist rect.bar").nth(b).click(); t = self.page.inner_text("#items")
            if "0 items in the bin" not in t and "Click a bar" not in t: counts.append(b); break
        self.assertTrue(counts, "no bar listed items")
        text = self.page.inner_text("#items"); self.assertRegex(text, r"\d+ items in the bin"); self.assertIn("Weight", text); self.assertGreater(self.page.locator("#items tr").count(), 1)
        self.page.locator("#hist rect.bar").nth(counts[0]).click(); self.assertIn("Click a bar", self.page.inner_text("#items"))     # clicking again clears it

    def test_unavailable_slices_explain_themselves(self):
        self.choose("#month", label="2026-10"); t = self.s1()                                  # 12-month: 2025-10 prices are almost all unpublished
        self.assertIn("not available", t); self.assertIn("Missing prices", t); self.assertIn("No weights were published for 2025-11", t)
        self.assertEqual(self.page.locator("#hist rect.bar").count(), 0)
        self.choose("#month", label="2012-03"); self.assertIn("Missing weights", self.s1()); self.assertIn("not available", self.s1())          # prices exist, but no weights at or before the base month
        self.choose("#month", label="2011-03"); self.assertIn("no price history", self.s1())
        self.choose("#month", label="2026-09"); t = self.s1()                                 # available, on weights from an earlier month
        self.assertNotIn("not available", t); self.assertIn("latest earlier month with weights, 2025-09", t)


if __name__ == "__main__":
    unittest.main()
