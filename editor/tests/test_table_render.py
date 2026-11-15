"""The table chart type in real headless Chrome against a committed fixture spec: a real HTML table (headers, group rows, formatted cells, blanks for null), and the PNG
export (SVG text version) completes without an error. Empty rows draw a notice. Uses the same Chrome harness as the scatter test; skipped, loudly, without Chrome."""
import json, sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor.tests.test_scatter_render import run_page

SPEC = json.loads((Path(__file__).parent / "fixtures" / "table_spec.json").read_text())


class TableRenderTests(unittest.TestCase):
    def test_draws_a_html_table_and_the_png_export_runs(self):
        r = run_page(SPEC)
        self.assertEqual(r["errors"], [], "the renderer or the PNG export threw")
        self.assertEqual(r["tableHeaders"], ["Industry", "1-month", "3m avg", "Wages, year over year", "Share (%)"])
        self.assertEqual(r["groupRows"], ["Total", "Goods"])
        self.assertEqual(r["tableRows"], [["All jobs", "+29", "51.3", "", "100.0%"], ["Total private", "−46", "54.0", "3.0%", "86.5%"], ["Construction", "+11", "15.0", "4.2%", ""]])
        self.assertEqual(r["downloads"], ["fixture-table.png"], "the PNG export did not complete")

    def test_empty_rows_draw_a_notice(self):
        r = run_page({**SPEC, "rows": []})
        self.assertEqual(r["errors"], []); self.assertEqual(r["tableHeaders"], []); self.assertIn("No data to draw", r["text"])


if __name__ == "__main__":
    unittest.main()
