"""Fonts reach published and draft pages. theme.css declares @font-face as url(fonts/<file>); every page links a copy of theme.css
(assets/<hash>/theme.css), so the font files must be copied to assets/<hash>/fonts/ and served there."""
import re, sys, tempfile, threading, unittest, urllib.request, urllib.error
from http.server import ThreadingHTTPServer
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble, server

ROOT = Path(__file__).resolve().parents[2]
SHARED = dict(assemble.SHARED_ASSET_FILES)


class ThemeFonts(unittest.TestCase):
    def test_every_font_declared_in_theme_css_is_in_the_shared_asset_list(self):
        declared = re.findall(r"url\(fonts/([^)]+)\)", (ROOT / "public/site/theme.css").read_text())
        self.assertTrue(declared)
        for name in declared:
            self.assertIn(f"fonts/{name}", SHARED, name)
            self.assertTrue(SHARED[f"fonts/{name}"].is_file(), name)

    def test_copy_assets_keeps_the_fonts_next_to_theme_css(self):
        for shared in (True, False):
            with tempfile.TemporaryDirectory() as td:
                ver = assemble.copy_assets(Path(td), shared=shared)
                d = Path(td) / "assets" / ver
                self.assertTrue((d / "theme.css").is_file())
                for name in SHARED:
                    if name.startswith("fonts/"): self.assertTrue((d / name).is_file(), name)

    def test_font_files_change_the_asset_hash(self):
        files = [(n, p) for n, p in assemble.SHARED_ASSET_FILES]
        without = [(n, p) for n, p in files if not n.startswith("fonts/")]
        self.assertNotEqual(assemble.asset_version(files), assemble.asset_version(without))


class ServedFonts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = ThreadingHTTPServer(("127.0.0.1", 0), server.Handler); cls.srv.state = server.State(0, pages={})
        cls.port = cls.srv.server_address[1]; cls.srv.state.port = cls.port
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls): cls.srv.shutdown()

    def code(self, path):
        try: return urllib.request.urlopen(f"http://127.0.0.1:{self.port}{path}").status
        except urllib.error.HTTPError as e: return e.code

    def test_draft_preview_route_serves_fonts(self):
        self.assertEqual(self.code("/static/reader/fonts/jost-400.ttf"), 200)
        self.assertEqual(self.code("/static/reader/fonts/nope.ttf"), 404)

    def test_published_asset_route_serves_fonts_from_the_current_hash_folder(self):
        ver = assemble.public_asset_version()
        if not (ROOT / "public/assets" / ver).is_dir(): self.skipTest("public/assets has not been rebuilt for this theme yet")
        self.assertEqual(self.code(f"/assets/{ver}/fonts/jost-400.ttf"), 200)
        self.assertEqual(self.code(f"/assets/{ver}/fonts/../theme.css"), 404)


if __name__ == "__main__":
    unittest.main()
