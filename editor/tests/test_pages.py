"""Extensibility: a second page on the Jobs collection and a cross-collection page (fixture collection 'fx') must be selectable
without leaking state, chart windows or prose between pages. Needs the real October build for the Jobs charts (skipped otherwise)."""
import json, shutil, sys, tempfile, threading, unittest, urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import registry, server, service
from editor.adapters import jobs

REAL = Path(__file__).resolve().parents[2]
HAVE_BUILD = (REAL / "collections/jobs/work/builds/build-20261106T133612Z-967a/manifest.json").exists()


class FxAdapter:
    """Fixture collection with its own build and reference period. No library."""
    @staticmethod
    def resolve_build(root=None, min_reference_month=None):
        return jobs.BuildRef("build-20260101T000000Z-fa11", "run-20260101T000000Z-fa11", "2026-Q3", "2026-10-01T00:00:00Z")

    @staticmethod
    def run_resolver(ref, placements, library=False, root=None):
        res = {p["occurrence"]: {"status": "built", "title": "FX " + p["chart_id"], "window_ok": True, "windows": [], "default_window": None,
                                  "spec": {"id": p["chart_id"], "title": "FX " + p["chart_id"], "subtitle": "fixture", "caption": "", "series": [], "data": []}} for p in placements}
        return {"results": res, "edition_id": None, "edition_status": None}


PAGES = """
collections: {jobs: {adapter: jobs}, fx: {adapter: fx}}
pages:
  - {id: fxa, title: Page A, kind: question, route: questions/fxa, story: content/questions/fxa/story.md, collections: [jobs]}
  - {id: fxb, title: Page B, kind: question, route: questions/fxb, story: content/questions/fxb/story.md, collections: [jobs]}
  - {id: fxmix, title: Mixed, kind: question, route: questions/fxmix, story: content/questions/fxmix/story.md, collections: [jobs, fx]}
"""


@unittest.skipUnless(HAVE_BUILD, "real October build not present")
class MultiPageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.t = tempfile.TemporaryDirectory(); cls.root = Path(cls.t.name)
        (cls.root / "p.yml").write_text(PAGES)
        cls.pages, _ = registry.load(cls.root / "p.yml", cls.root)
        service.ADAPTERS["fx"] = FxAdapter
        cls.state = server.State(0, pages=cls.pages)
        cls.srv = ThreadingHTTPServer(("127.0.0.1", 0), server.Handler); cls.srv.state = cls.state
        cls.port = cls.srv.server_address[1]; cls.state.port = cls.port
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown(); service.ADAPTERS.pop("fx", None); cls.t.cleanup()
        for pid in cls.pages: shutil.rmtree(server.WORK / "preview" / pid, ignore_errors=True); (server.WORK / "state" / f"{pid}.json").unlink(missing_ok=True)

    def call(self, method, path, body=None):
        B = f"http://127.0.0.1:{self.port}"
        req = urllib.request.Request(B + path, method=method, data=json.dumps(body).encode() if body is not None else None, headers={"Origin": B, "Content-Type": "application/json"})
        try:
            r = urllib.request.urlopen(req); return r.status, json.loads(r.read())
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read())

    def test_pages_are_listed_and_stories_do_not_leak(self):
        code, ps = self.call("GET", "/api/pages"); self.assertEqual(sorted(p["id"] for p in ps), ["fxa", "fxb", "fxmix"])
        _, a = self.call("GET", "/api/page/fxa"); _, b = self.call("GET", "/api/page/fxb")
        ta, tb = "Alpha prose.\n\n{{chart jobs/jobs-unemployment-rate window=12m}}\n", "Beta prose.\n\n{{chart jobs/jobs-unemployment-rate}}\n"
        self.assertEqual(self.call("PUT", "/api/page/fxa/story", {"text": ta, "base_revision": a["revision"]})[0], 200)
        self.assertEqual(self.call("PUT", "/api/page/fxb/story", {"text": tb, "base_revision": b["revision"]})[0], 200)
        _, a2 = self.call("GET", "/api/page/fxa"); _, b2 = self.call("GET", "/api/page/fxb")
        self.assertEqual((a2["text"], b2["text"]), (ta, tb))
        self.assertEqual(a2["info"]["cards"]["jobs/jobs-unemployment-rate|12m"]["default_window"], "12m")      # A's window override
        self.assertEqual(b2["info"]["cards"]["jobs/jobs-unemployment-rate|"]["default_window"], "24m")          # B inherits the chart default
        self.assertNotIn("jobs/jobs-unemployment-rate|12m", b2["info"]["cards"])
        # a stale revision on A (another tab) must not touch B
        code, _ = self.call("PUT", "/api/page/fxa/story", {"text": "clobber", "base_revision": "stale"}); self.assertEqual(code, 409)
        self.assertEqual(self.call("GET", "/api/page/fxb")[1]["text"], tb)
        self.assertNotEqual(a2["revision"], b2["revision"])

    def test_collection_not_allowed_on_page(self):
        info = self.state.card_info(self.pages["fxa"], "{{chart fx/anything}}\n")
        self.assertEqual(info["cards"]["fx/anything|"]["status"], "unknown")
        self.assertTrue(any("not allowed" in d["message"] for d in info["diagnostics"]))

    def test_cross_collection_page_shows_each_sources_period(self):
        page = self.pages["fxmix"]; text = "Mixed.\n\n{{chart jobs/jobs-unemployment-rate}}\n\n{{chart fx/series-1}}\n"
        out = self.root / "out_mix"; s = service.render_files(page, text, out)
        idx = (out / "index.html").read_text()
        self.assertIn("BLS jobs report through October 2026", idx); self.assertIn("fx through 2026-Q3", idx)   # footer prints each collection's own vintage
        self.assertEqual(idx.count('class="mount" data-occ='), 2)
        self.assertEqual({x["collection"] for x in s["meta"]["sources"]}, {"jobs", "fx"})


if __name__ == "__main__":
    unittest.main()
