"""The scatter chart type, run in real headless Chrome against a committed fixture spec: it draws (dots, fit line, confidence band, legend), the PNG
export path runs without throwing (it threw before: toPng reads spec.series and a scatter has groups), and empty data draws a notice, not NaN axes.
Skipped, loudly, only when no Chrome is installed (set CHROME_BIN)."""
import json, subprocess, sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import thumbs

ROOT = Path(__file__).resolve().parents[2]
SPEC = json.loads((Path(__file__).parent / "fixtures" / "scatter_spec.json").read_text())
SITE = (ROOT / "public" / "site").as_uri()

PAGE = """<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="%(site)s/theme.css"><link rel="stylesheet" href="%(site)s/style.css"></head><body>
<main class="wrap"><div class="mount" id="m"></div></main>
<script src="%(site)s/vendor/d3-7.9.0.min.js"></script><script src="%(site)s/vendor/plot-0.6.16.umd.min.js"></script><script src="%(site)s/png-export.js"></script><script src="%(site)s/renderer.js"></script>
<pre id="out"></pre>
<script>
var R = {errors: [], downloads: []};
window.addEventListener("error", function (e) { R.errors.push(String(e.message)); });
window.addEventListener("unhandledrejection", function (e) { R.errors.push("rejection: " + e.reason); });
HTMLAnchorElement.prototype.click = function () { R.downloads.push(this.download || "(none)"); };
try {
  JobsChart.render(document.getElementById("m"), %(spec)s);
  var m = document.getElementById("m"), svg = m.querySelector("svg");
  R.dots = m.querySelectorAll("svg circle").length; R.hasSvg = !!svg;
  R.text = m.textContent; R.nan = /NaN/.test(m.innerHTML);
  R.bandPaths = [].slice.call(m.querySelectorAll("path")).filter(function (p) { var d = p.getAttribute("d") || ""; return d.length > 200 && /[Zz]$/.test(d); }).length;   // the band is a closed area; the fit line is open
  var tb = m.querySelector("table");
  R.tableHeaders = tb ? [].slice.call(tb.querySelectorAll("thead th")).map(function (x) { return x.textContent; }) : [];
  R.groupRows = tb ? [].slice.call(tb.querySelectorAll("tr.group th")).map(function (x) { return x.textContent; }) : [];
  R.tableRows = tb ? [].slice.call(tb.querySelectorAll("tbody tr:not(.group)")).map(function (tr) { return [].slice.call(tr.children).map(function (x) { return x.textContent; }); }) : [];
  var btn = m.querySelector("button.dl");
  if (btn) { btn.click(); var form = document.querySelector("dialog form"); if (form) form.requestSubmit(); }
} catch (e) { R.errors.push("render: " + e.message); }
setTimeout(function () { document.getElementById("out").textContent = JSON.stringify(R); }, 2500);
</script></body></html>"""


def run_page(spec):
    chrome = thumbs.chrome_path()
    if not chrome:
        raise unittest.SkipTest("NO CHROME FOUND: the scatter render check did not run. Install Google Chrome or set CHROME_BIN.")
    with tempfile.TemporaryDirectory() as t:
        f = Path(t) / "p.html"; f.write_text(PAGE % {"site": SITE, "spec": json.dumps(spec).replace("</", "<\\/")})
        out = subprocess.run([chrome, "--headless", "--disable-gpu", "--no-sandbox", "--virtual-time-budget=6000", "--dump-dom", f.as_uri()], capture_output=True, text=True, timeout=60).stdout
    start = out.find('<pre id="out">'); assert start >= 0, "page did not finish: " + out[:300]
    return json.loads(out[start + len('<pre id="out">'): out.find("</pre>", start)].replace("&quot;", '"').replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">"))


class ScatterRenderTests(unittest.TestCase):
    def test_draws_and_the_png_export_runs(self):
        r = run_page(SPEC)
        self.assertEqual(r["errors"], [], "the renderer or the PNG export threw")
        self.assertTrue(r["hasSvg"]); self.assertEqual(r["dots"], 40)                  # the null-y row is skipped
        self.assertFalse(r["nan"])
        self.assertGreaterEqual(r["bandPaths"], 1, "no confidence band drawn for fit_ci 0.95")
        for label in ("High share", "Low share", "Linear fit"):
            self.assertIn(label, r["text"])
        self.assertEqual(r["downloads"], ["fixture-scatter.png"], "the PNG export did not complete")

    def test_no_band_without_fit_ci(self):
        r = run_page({k: v for k, v in SPEC.items() if k != "fit_ci"})
        self.assertEqual(r["errors"], []); self.assertEqual(r["bandPaths"], 0)

    def test_empty_and_all_null_data_draw_a_notice(self):
        for data in ([], [{"name": "a", "x": None, "y": 1}, {"name": "b", "x": 2, "y": None}]):
            r = run_page({**SPEC, "data": data})
            self.assertEqual(r["errors"], []); self.assertFalse(r["hasSvg"]); self.assertFalse(r["nan"]); self.assertIn("No data to draw", r["text"])


if __name__ == "__main__":
    unittest.main()
