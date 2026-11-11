"""Page footer names the collection's data agency: collections/<name>/config.yml `editor.data_source`, default BLS."""
import sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble


class FooterSourceTests(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory(); self.root = Path(self.t.name)
        for name, text in (("plain", "release: plain\neditor:\n  library_title: All graphics\n"), ("other", "release: other\neditor:\n  data_source: BEA\n"), ("bare", "release: bare\n")):
            d = self.root / "collections" / name; d.mkdir(parents=True); (d / "config.yml").write_text(text)

    def tearDown(self):
        self.t.cleanup()

    def test_default_is_bls(self):
        for name in ("plain", "bare", "no-such-collection", ""):
            self.assertEqual(assemble.data_source(name, self.root), "BLS", name)

    def test_override_from_config(self):
        self.assertEqual(assemble.data_source("other", self.root), "BEA")

    def test_real_collections(self):
        self.assertEqual(assemble.data_source("cpi"), "BLS"); self.assertEqual(assemble.data_source("jobs"), "BLS")
        self.assertEqual(assemble.data_source("pce"), "BEA")

    def test_library_footer_uses_the_source(self):
        meta = {"build_id": "build-20260101T000000Z-aaaa", "reference_month": "2026-09"}
        kw = dict(mode="draft", home_href="index.html", ver="x")
        self.assertIn("Data: BLS. Build", assemble.build_library(meta, "<p></p>", **kw))
        html = assemble.build_library(meta, "<p></p>", source="BEA", **kw)
        self.assertIn("Data: BEA. Build", html); self.assertNotIn("Data: BLS", html)


if __name__ == "__main__":
    unittest.main()
