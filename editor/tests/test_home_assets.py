"""The editor server serves the homepage's public assets (self-hosted fonts and the illustration) so the homepage
looks the same when opened through it, and still serves nothing else from public/site/fonts."""
import sys, threading, unittest, urllib.request, urllib.error
from http.server import ThreadingHTTPServer
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import server

ROOT = Path(__file__).resolve().parents[2]


class HomeAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = ThreadingHTTPServer(("127.0.0.1", 0), server.Handler); cls.srv.state = server.State(0, pages={})
        cls.port = cls.srv.server_address[1]; cls.srv.state.port = cls.port
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls): cls.srv.shutdown()

    def get(self, path):
        try:
            r = urllib.request.urlopen(f"http://127.0.0.1:{self.port}{path}"); return r.status, r.headers.get_content_type(), r.read()
        except urllib.error.HTTPError as e:
            return e.code, None, b""

    def test_every_font_and_the_illustration_are_served(self):
        fonts = sorted((ROOT / "public/site/fonts").iterdir())
        self.assertTrue(fonts and all(f.suffix == ".ttf" for f in fonts))
        for f in fonts:
            code, _, body = self.get(f"/site/fonts/{f.name}")
            self.assertEqual((code, body), (200, f.read_bytes()), f.name)
        code, ctype, _ = self.get("/site/wide-collaboration.png")
        self.assertEqual((code, ctype), (200, "image/png"))

    def test_theme_css_references_only_files_that_exist(self):
        import re
        css = (ROOT / "public/site/theme.css").read_text()
        names = re.findall(r"url\(fonts/([^)]+)\)", css)
        self.assertTrue(names)
        for name in names:
            self.assertTrue((ROOT / "public/site/fonts" / name).is_file(), name)

    def test_allowlist_stays_closed(self):
        for path in ("/site/fonts/missing.ttf", "/site/fonts/", "/site/fonts/../home.css", "/site/fonts/a.php", "/site/style.css"):
            self.assertNotEqual(self.get(path)[0], 200, path)


if __name__ == "__main__":
    unittest.main()
