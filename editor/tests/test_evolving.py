"""The standing writeups: a release never blanks or loses one, and it cannot be republished over new data without being updated."""
import json, sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import registry, service
from editor.adapters import jobs
from editor.adapters.base import BuildError

PAGES = """
collections: {gdp: {}}
pages:
  - {id: gdp, title: GDP, kind: update, route: releases/gdp, story: content/releases/gdp/story.md, collections: [gdp]}
"""
TEXT = "## Growth\n\nGrowth was 4.3%.\n\n{{chart gdp/gdp-contributions}}\n"
CHARTS = "{{chart gdp/gdp-contributions}}\n"


def ref(month, build):
    return jobs.BuildRef(build, "run", month, "2026-12-23T00:00:00Z")


class Evolving(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.root = Path(t.name)
        (self.root / "editor").mkdir(); (self.root / "editor/pages.yml").write_text(PAGES)
        self.page = registry.load(self.root / "editor/pages.yml", root=self.root)[0]["gdp"]
        self.dir = self.root / "content/releases/gdp"; self.content = self.root / "content"
        self.dir.mkdir(parents=True); (self.dir / "story.md").write_text(TEXT)
        (self.dir / "edition.json").write_text(json.dumps({"reference_month": "2026-09"}))
        self.freeze("2026-09", "b2", TEXT); self.published = []

    def freeze(self, month, build, text):
        d = self.dir / month; d.mkdir(exist_ok=True)
        (d / "story.md").write_text(text); (d / "edition.json").write_text(json.dumps({"build_id": build, "reference_month": month}))

    def run_with(self, r, fn, **kw):
        def publish(page, text, refs, *a, **k):
            self.published.append(text); self.freeze(r.reference_month, r.build_id, text); return {}
        adapter = mock.Mock(); adapter.resolve_build.return_value = r; adapter.build_dir.return_value = self.root / "build"
        with mock.patch.dict(service.ADAPTERS, {"gdp": adapter}), mock.patch.object(service, "publish", publish), \
             mock.patch.object(service, "resolve_page", return_value={}), mock.patch.object(service, "publish_problems", return_value=[]):
            return fn(self.page, self.root / "stage", content_root=self.content, **kw)

    def archived(self): return [p.read_text() for p in sorted((self.dir / "archive").glob("*.md"))]

    def test_later_estimate_keeps_the_text_and_requires_an_update(self):
        r = ref("2026-09", "b3")
        self.run_with(r, service.publish_graphics)
        self.assertEqual(self.published, [CHARTS]); self.assertEqual((self.dir / "story.md").read_text(), TEXT)
        self.assertEqual(self.archived(), [TEXT]); self.assertTrue(service.writeup_pending(self.page, self.content))
        with self.assertRaisesRegex(BuildError, "has not changed"): self.run_with(r, service.publish_text)
        new = TEXT.replace("4.3%", "4.1%"); (self.dir / "story.md").write_text(new)
        self.run_with(r, service.publish_text)
        self.assertEqual(self.published[-1], new); self.assertFalse(service.writeup_pending(self.page, self.content))

    def test_new_quarter_carries_the_whole_text(self):
        r = ref("2026-12", "b4")
        self.run_with(r, service.publish_graphics)
        self.assertEqual(self.published, [CHARTS]); self.assertEqual((self.dir / "story.md").read_text(), TEXT); self.assertEqual(self.archived(), [TEXT])
        with self.assertRaisesRegex(BuildError, "has not changed"): self.run_with(r, service.publish_text)
        self.run_with(r, service.publish_text, reviewed_unchanged=True); self.assertEqual(self.published[-1], TEXT)

    def test_text_for_another_quarter_or_without_prose_is_refused(self):
        with self.assertRaisesRegex(BuildError, "run the release first"): self.run_with(ref("2026-12", "b4"), service.publish_text)
        (self.dir / "story.md").write_text(CHARTS)
        with self.assertRaisesRegex(BuildError, "no text"): self.run_with(ref("2026-09", "b3"), service.publish_text)

    def test_a_first_estimate_leaves_out_only_the_charts_that_need_an_earlier_one(self):
        (self.dir / "story.md").write_text(TEXT + "\n{{chart gdp/gdp-revisions-measures}}\n"); (self.root / "build").mkdir()
        res = {"gdp-contributions": {"status": "built"}, "gdp-revisions-measures": {"status": "pending", "reason": "The advance estimate is the first of its quarter: there is no earlier estimate to compare with."},
               "gdp-x": {"status": "pending", "reason": "Table missing"}}
        for estimate, gaps in (("advance", {"gdp-revisions-measures"}), ("second", set())):
            (self.root / "build/manifest.json").write_text(json.dumps({"estimate": estimate, "results": res}))
            self.assertEqual(service.first_estimate_gaps(self.root / "build"), gaps)
        (self.root / "build/manifest.json").write_text(json.dumps({"estimate": "advance", "results": res}))
        self.run_with(ref("2026-12", "b4"), service.publish_graphics); self.assertEqual(self.published, [CHARTS])

    def test_a_page_with_no_text_is_never_pending(self):
        (self.dir / "story.md").write_text(CHARTS); self.freeze("2026-09", "b3", CHARTS)
        self.assertFalse(service.writeup_pending(self.page, self.content))


if __name__ == "__main__": unittest.main()
