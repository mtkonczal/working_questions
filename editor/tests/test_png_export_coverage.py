"""Coverage and end-to-end PNG export verification across all Data Visualization Lab pieces
and the main chart renderer (public/site/renderer.js -> MacroDeskPng).
"""
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble, thumbs

ROOT = Path(__file__).resolve().parents[2]
PUBLIC = ROOT / "public"
LAB_SLUGS = [
    "labor-market",
    "ces-industry-explorer",
    "ai-occupations",
    "gdp-gdi",
    "inflation-distribution",
    "labor-share",
    "completed-fertility",
]


class PngExportStaticCoverageTests(unittest.TestCase):
    def test_shared_png_module_is_wired_into_assemble_and_renderer(self):
        self.assertTrue((PUBLIC / "site" / "png-export.js").is_file())
        shared_names = [name for name, _ in assemble.SHARED_ASSET_FILES]
        self.assertIn("png-export.js", shared_names)
        assemble_src = (ROOT / "editor" / "assemble.py").read_text()
        self.assertIn("png-export.js", assemble_src)
        renderer_src = (PUBLIC / "site" / "renderer.js").read_text()
        self.assertIn("MacroDeskPng.exportPng", renderer_src)
        self.assertIn("MacroDeskPng.choosePngTitle", renderer_src)

    def test_every_lab_piece_uses_shared_png_export_without_legacy_exporters(self):
        for slug in LAB_SLUGS:
            pub_dir = PUBLIC / "lab" / slug
            html_path = pub_dir / "index.html"
            js_path = pub_dir / "piece.js"
            self.assertTrue(html_path.is_file(), f"missing published {html_path}")
            self.assertTrue(js_path.is_file(), f"missing published {js_path}")

            html_text = html_path.read_text()
            js_text = js_path.read_text()
            self.assertRegex(
                html_text,
                r'assets/[0-9a-f]{10}/png-export\.js',
                f"{slug}: published index.html must link fingerprinted png-export.js",
            )
            self.assertTrue(
                "MacroDeskPng.openTitleDialog" in js_text or "MacroDeskPng.attachExportBar" in js_text,
                f"{slug}: must open shared title dialog or attach export bar",
            )
            self.assertIn("MacroDeskPng.exportPng", js_text, f"{slug}: must call shared MacroDeskPng.exportPng")
            self.assertNotIn("toDataURL", js_text, f"{slug}: legacy canvas.toDataURL exporter should be removed")
            self.assertNotIn("Bodoni Moda", js_text, f"{slug}: legacy Bodoni Moda PNG font should be removed")


DRIVER = """<!doctype html><html><body>
<iframe id="f" src="%(src)s" style="width:1280px;height:1400px;border:0"></iframe>
<pre id="out"></pre>
<script>
var R = {errors: [], exports: []};
function finish() { document.getElementById("out").textContent = JSON.stringify(R); }
document.getElementById("f").addEventListener("load", function () {
  var win = this.contentWindow, doc = this.contentDocument;
  win.addEventListener("error", function (e) { R.errors.push(String(e.message || e)); });
  win.addEventListener("unhandledrejection", function (e) { R.errors.push("rejection: " + e.reason); });
  var downloads = [];
  win.HTMLAnchorElement.prototype.click = function () { downloads.push(this.download || "(none)"); };
  var origBlob = win.HTMLCanvasElement.prototype.toBlob;
  var lastHeader = null;
  win.HTMLCanvasElement.prototype.toBlob = function (cb, type) {
    return origBlob.call(this, function (blob) {
      if (blob) {
        blob.slice(0, 8).arrayBuffer().then(function (buf) {
          lastHeader = Array.from(new Uint8Array(buf));
          cb(blob);
        });
      } else {
        cb(blob);
      }
    }, type);
  };
  (async function () {
    try {
      await new Promise(function (r) { setTimeout(r, 450); });
      var cases = %(cases)s;
      for (var i = 0; i < cases.length; i++) {
        var c = cases[i];
        lastHeader = null;
        if (c.pre) {
          var preEl = doc.querySelector(c.pre);
          if (!preEl) throw new Error("Missing pre selector: " + c.pre);
          preEl.click();
          await new Promise(function (r) { setTimeout(r, 250); });
        }
        var btn = doc.querySelector(c.btn);
        if (!btn) throw new Error("Missing button: " + c.btn);
        if (btn.disabled) throw new Error("Disabled button: " + c.btn);
        btn.click();
        await new Promise(function (r) { setTimeout(r, 80); });
        var dlg = doc.querySelector("dialog.title-dialog[open]");
        var pop = !dlg ? Array.from(doc.querySelectorAll(".fig-title-pop")).find(function (p) { return !p.hidden; }) : null;
        if (!dlg && !pop) throw new Error("Title dialog did not open for " + c.btn);
        var boxEl = dlg || pop;
        var dlgTop = Math.round(boxEl.getBoundingClientRect().top);
        var btnTop = Math.round(btn.getBoundingClientRect().top);
        var form = boxEl.querySelector("form");
        form.requestSubmit();
        for (var w = 0; w < 400; w++) {
          await new Promise(function (r) { setTimeout(r, 20); });
          if (win.MacroDeskPng && win.MacroDeskPng._lastExport && downloads.length > i) break;
        }
        var exp = win.MacroDeskPng && win.MacroDeskPng._lastExport;
        if (!exp || downloads.length <= i) throw new Error("Export did not finish for " + c.btn);
        R.exports.push({
          btn: c.btn,
          download: downloads[i],
          filename: exp.filename,
          width: exp.width,
          height: exp.height,
          plotWidth: exp.plotWidth,
          drawWidth: exp.drawWidth,
          drawX: exp.drawX,
          brandText: exp.brandText,
          caption: exp.caption,
          blobSize: exp.blob ? exp.blob.size : 0,
          pngHeader: lastHeader,
          dlgTop: dlgTop,
          btnTop: btnTop
        });
        if (c.post) {
          var postEl = doc.querySelector(c.post);
          if (postEl) postEl.click();
          await new Promise(function (r) { setTimeout(r, 120); });
        }
      }
    } catch (err) {
      R.errors.push(err && err.stack ? err.stack : String(err));
    }
    finish();
  })();
});
</script></body></html>"""


def run_browser_export(page_rel, cases, query=""):
    chrome = thumbs.chrome_path()
    if not chrome:
        raise unittest.SkipTest("NO CHROME FOUND: PNG export browser check did not run.")
    src = (PUBLIC / page_rel).resolve().as_uri() + query
    with tempfile.TemporaryDirectory() as t:
        f = Path(t) / "driver.html"
        f.write_text(DRIVER % {"src": src, "cases": json.dumps(cases)})
        proc = subprocess.run(
            [
                chrome,
                "--headless",
                "--disable-gpu",
                "--no-sandbox",
                "--allow-file-access-from-files",
                f"--user-data-dir={t}/chrome-profile",
                "--virtual-time-budget=30000",
                "--dump-dom",
                f.as_uri(),
            ],
            capture_output=True,
            text=True,
            timeout=60,
        )
    out = proc.stdout
    start = out.find('<pre id="out">')
    assert start >= 0, f"{page_rel} did not finish (rc={proc.returncode}): {proc.stderr[:300]} {out[:300]}"
    raw = out[start + len('<pre id="out">') : out.find("</pre>", start)]
    return json.loads(raw.replace("&quot;", '"').replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">"))


class PngExportBrowserTests(unittest.TestCase):
    def assertValidExports(self, res, expected_count):
        self.assertEqual(res["errors"], [], f"browser errors: {res['errors']}")
        self.assertEqual(len(res["exports"]), expected_count)
        for exp in res["exports"]:
            self.assertEqual(exp["brandText"], "Mike Konczal | workingmacro.org")
            self.assertGreaterEqual(exp["width"], 2160)
            self.assertGreater(exp["height"], 600)
            self.assertGreater(exp["blobSize"], 5000)
            self.assertEqual(exp["pngHeader"], [137, 80, 78, 71, 13, 10, 26, 10])
            self.assertNotRegex(exp["caption"], r"Mike Konczal\.?\s*$")
            self.assertTrue(exp["download"].endswith(".png"))

    def test_labor_market_exports(self):
        res = run_browser_export(
            "lab/labor-market/index.html",
            [{"pre": ".tile.inspectable .history-open", "btn": "#history-dialog button[name=png]", "post": "#history-dialog button[name=close]"}],
        )
        self.assertValidExports(res, 1)

    def test_ces_industry_explorer_exports(self):
        res = run_browser_export(
            "lab/ces-industry-explorer/index.html",
            [
                {"btn": "#dl-scatter-png"},
                {"btn": "#dl-jobs-png"},
                {"btn": "#dl-wagepct-png"},
            ],
        )
        self.assertValidExports(res, 3)

    def test_ai_occupations_exports_and_embedded_dialog_positioning(self):
        res = run_browser_export(
            "lab/ai-occupations/index.html",
            [
                {"btn": "#dl-scatter-png"},
                {"btn": "#dl-jobs-png"},
                {"btn": "#dl-jobspct-png"},
            ],
            query="?embed=1",
        )
        self.assertValidExports(res, 3)
        for exp in res["exports"]:
            self.assertLess(abs(exp["dlgTop"] - exp["btnTop"]), 400, f"embedded dialog too far from trigger: {exp}")

    def test_gdp_gdi_export(self):
        res = run_browser_export(
            "lab/gdp-gdi/index.html",
            [{"pre": ".card-slot .insight .inspect-title", "btn": "#account-chart button[name=png]", "post": "#account-chart button[name=close]"}],
        )
        self.assertValidExports(res, 1)

    def test_inflation_distribution_exports(self):
        res = run_browser_export(
            "lab/inflation-distribution/index.html",
            [{"btn": "#download"}, {"btn": "#history-download"}],
        )
        self.assertValidExports(res, 2)

    def test_labor_share_export(self):
        res = run_browser_export("lab/labor-share/index.html", [{"btn": "#btn-png"}])
        self.assertValidExports(res, 1)

    def test_completed_fertility_export(self):
        res = run_browser_export("lab/completed-fertility/index.html", [{"btn": "#dl-png"}])
        self.assertValidExports(res, 1)

    def assertFullWidthExports(self, res, expected_count):
        self.assertValidExports(res, expected_count)
        for exp in res["exports"]:
            self.assertEqual(exp["width"], 2400, f"expected 2400px retina width: {exp}")
            self.assertEqual(exp["drawWidth"], exp["plotWidth"], f"plot did not fill full PNG width: {exp}")
            self.assertEqual(exp["plotWidth"], 1128, f"unexpected plotWidth: {exp}")
            self.assertEqual(exp["drawX"], 36, f"unexpected drawX: {exp}")

    def test_main_question_chart_export(self):
        res = run_browser_export("questions/ai-effects/index.html", [{"btn": ".briefing-figure button.dl"}])
        self.assertFullWidthExports(res, 1)

    def test_ai_effects_numeric_line_and_category_bar_full_width(self):
        res = run_browser_export(
            "questions/ai-effects/index.html",
            [{"btn": "#c-o5 button.dl"}, {"btn": "#c-o4 button.dl"}],
        )
        self.assertFullWidthExports(res, 2)

    def test_interest_rates_yield_curve_and_waterfall_full_width(self):
        res = run_browser_export(
            "questions/interest-rates/index.html",
            [{"btn": "#c-o1 button.dl"}, {"btn": "#c-o2 button.dl"}],
        )
        self.assertFullWidthExports(res, 2)

    def test_deportations_month_lines_and_scatter_full_width(self):
        res = run_browser_export(
            "questions/deportations-native-workers/index.html",
            [{"btn": "#c-o1 button.dl"}, {"btn": "#c-o4 button.dl"}],
        )
        self.assertFullWidthExports(res, 2)

    def test_ipums_age_profile_full_width(self):
        res = run_browser_export("releases/ipums/index.html", [{"btn": "#c-o4 button.dl"}])
        self.assertFullWidthExports(res, 1)

    def test_wage_price_timing_full_width(self):
        res = run_browser_export("questions/wage-price-timing/index.html", [{"btn": "#c-o1 button.dl"}])
        self.assertFullWidthExports(res, 1)

    def test_jobs_table_full_width(self):
        res = run_browser_export("releases/jobs/index.html", [{"btn": "#c-o8 button.dl"}])
        self.assertFullWidthExports(res, 1)

    def test_visible_footer_click_again_png_export(self):
        chrome = thumbs.chrome_path()
        if not chrome:
            raise unittest.SkipTest("NO CHROME FOUND: PNG export browser check did not run.")
        src = (PUBLIC / "questions/ai-effects/index.html").resolve().as_uri()
        driver = """<!doctype html><html><body>
<iframe id="f" src="%(src)s" style="width:1280px;height:1400px;border:0"></iframe>
<pre id="out"></pre>
<script>
var R = {errors: [], armedPng: null, armedCopy: null, disarmedCopy: null, download: null, width: 0, blobSize: 0};
document.getElementById("f").addEventListener("load", function () {
  var win = this.contentWindow, doc = this.contentDocument;
  win.addEventListener("error", function (e) { R.errors.push(String(e.message || e)); });
  win.addEventListener("unhandledrejection", function (e) { R.errors.push("rejection: " + e.reason); });
  var downloads = [];
  win.HTMLAnchorElement.prototype.click = function () { downloads.push(this.download || "(none)"); };
  (async function () {
    try {
      await new Promise(function (r) { setTimeout(r, 450); });
      var copyBtn = doc.querySelector('.fig-footer-tools button[data-fig-action="copy"]');
      var pngBtn = doc.querySelector('.fig-footer-tools button[data-fig-action="png"]');
      if (!copyBtn || !pngBtn) throw new Error("Missing visible Copy/PNG buttons");
      copyBtn.click();
      R.armedCopy = copyBtn.getAttribute("aria-expanded");
      doc.dispatchEvent(new win.KeyboardEvent("keydown", { key: "Escape" }));
      R.disarmedCopy = copyBtn.getAttribute("aria-expanded");
      pngBtn.click();
      R.armedPng = pngBtn.getAttribute("aria-expanded");
      pngBtn.click();
      for (var w = 0; w < 400; w++) {
        await new Promise(function (r) { setTimeout(r, 20); });
        if (win.MacroDeskPng && win.MacroDeskPng._lastExport && downloads.length) break;
      }
      R.download = downloads[0] || null;
      R.width = win.MacroDeskPng._lastExport ? win.MacroDeskPng._lastExport.width : 0;
      R.blobSize = win.MacroDeskPng._lastExport ? win.MacroDeskPng._lastExport.blob.size : 0;
    } catch (err) {
      R.errors.push(err && err.stack ? err.stack : String(err));
    }
    document.getElementById("out").textContent = JSON.stringify(R);
  })();
});
</script></body></html>""" % {"src": src}
        with tempfile.TemporaryDirectory() as t:
            f = Path(t) / "driver.html"
            f.write_text(driver)
            proc = subprocess.run(
                [
                    chrome, "--headless", "--disable-gpu", "--no-sandbox",
                    "--allow-file-access-from-files", f"--user-data-dir={t}/chrome-profile",
                    "--virtual-time-budget=30000", "--dump-dom", f.as_uri(),
                ],
                capture_output=True, text=True, timeout=60,
            )
        out = proc.stdout
        start = out.find('<pre id="out">')
        self.assertGreaterEqual(start, 0, proc.stderr[:300])
        raw = out[start + len('<pre id="out">') : out.find("</pre>", start)]
        res = json.loads(raw.replace("&quot;", '"').replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">"))
        self.assertEqual(res["errors"], [])
        self.assertEqual(res["armedCopy"], "true")
        self.assertEqual(res["disarmedCopy"], "false")
        self.assertEqual(res["armedPng"], "true")
        self.assertTrue((res["download"] or "").endswith(".png"))
        self.assertGreaterEqual(res["width"], 2160)
        self.assertGreater(res["blobSize"], 5000)


if __name__ == "__main__":
    unittest.main()
