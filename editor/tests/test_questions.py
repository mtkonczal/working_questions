"""Question pages: dated snapshots over several collections, the registry (questions.yml + CLI), the archive, staleness, and the guarantee that
release editions still rebuild byte-for-byte. Needs the real jobs and jolts builds (skipped otherwise)."""
import filecmp, json, shutil, sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble, editions, questions, registry, service
from editor.adapters.base import BuildError, BuildRef, verify_hashes

REAL = Path(__file__).resolve().parents[2]


def real_builds():
    try:
        return {c: service.ADAPTERS[c].resolve_build() for c in ("jobs", "jolts")}
    except BuildError:
        return None


PAGES = """
collections: {jobs: {adapter: jobs}, jolts: {}}
pages:
  - {id: test-q, title: Test question, kind: question, route: questions/test-q, story: content/questions/test-q/story.md, collections: [jobs, jolts]}
"""
STORY = "Both sources.\n\n{{chart jobs/jobs-unemployment-rate}}\n\n{{chart jolts/jolts-matching-efficiency}}\n"


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory(); self.root = Path(self.t.name); self.content = self.root / "content"
        for slug in "abcdefg":
            questions.add(slug, f"Question {slug}?", "2026-11-01", content_root=self.content)
    def tearDown(self): self.t.cleanup()

    def test_current_orders_and_caps_at_five(self):
        for s in "abcde": questions.set_current(s, content_root=self.content)
        self.assertEqual([e["slug"] for e in questions.current(questions.load(self.content))], list("abcde"))
        with self.assertRaises(questions.QuestionsError): questions.set_current("f", content_root=self.content)
        questions.set_current("f", position=1, allow_more=True, content_root=self.content)
        cur = questions.current(questions.load(self.content))
        self.assertEqual([e["slug"] for e in cur], list("fabcde")); self.assertEqual([e["order"] for e in cur], [1, 2, 3, 4, 5, 6])

    def test_archive_closes_the_gap_and_keeps_the_entry(self):
        for s in "abc": questions.set_current(s, content_root=self.content)
        questions.archive("b", content_root=self.content)
        es = {e["slug"]: e for e in questions.load(self.content)}
        self.assertEqual((es["b"]["status"], es["b"]["order"]), ("archived", None)); self.assertEqual((es["a"]["order"], es["c"]["order"]), (1, 2))

    def test_unknown_and_duplicate_slugs_are_refused(self):
        with self.assertRaises(questions.QuestionsError): questions.set_current("nope", content_root=self.content)
        with self.assertRaises(questions.QuestionsError): questions.add("a", "Again?", "2026-11-02", content_root=self.content)

    def test_archive_page_lists_all_questions_with_a_filter_and_unpublished_are_not_links(self):
        questions.set_current("a", content_root=self.content)
        public = self.root / "public"; questions.write_index(public, self.content)
        h = (public / "questions/index.html").read_text()
        self.assertEqual(h.count('class="q"'), 7); self.assertIn('id="find"', h); self.assertNotIn("<a href=\"a/index.html\"", h)   # no snapshot yet: plain text
        idx = json.loads((public / "questions/index.json").read_text()); self.assertEqual(idx["current"], ["a"])


@unittest.skipUnless(real_builds(), "real jobs and jolts builds not present")
class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory(); self.tmp = Path(self.t.name)
        (self.tmp / "p.yml").write_text(PAGES)
        self.pages, _ = registry.load(self.tmp / "p.yml", self.tmp); self.page = self.pages["test-q"]
        (self.tmp / "public/site/vendor").mkdir(parents=True)
        for n, src in assemble.VENDOR_FILES: shutil.copyfile(src, self.tmp / "public/site/vendor" / n)
        self.public, self.content = self.tmp / "public", self.tmp / "content"
        questions.add("test-q", "Does the test pass?", "2026-11-11", "A fixture question.", content_root=self.content)
        questions.set_current("test-q", content_root=self.content)
        self.refs = real_builds()
    def tearDown(self): self.t.cleanup()

    def publish(self, text=STORY, rev="r1"):
        return service.publish(self.page, text, self.refs, rev, self.tmp / "stage", self.public, self.content)

    def test_publish_freezes_one_build_per_collection_and_keys_by_date(self):
        rec = self.publish(); day = rec["snapshot_date"]
        out = self.public / "questions/test-q" / day
        idx = (out / "index.html").read_text()
        self.assertEqual(idx.count('class="mount" data-occ='), 2); self.assertNotIn("DRAFT preview", idx)
        self.assertIn("jobs through", idx); self.assertIn("jolts through", idx)                 # the data vintage of each collection is on the page
        self.assertNotIn("library.html", idx)
        fz = self.content / "questions/test-q" / day
        self.assertEqual((fz / "story.md").read_text(), STORY)
        ed = json.loads((fz / "edition.json").read_text()); self.assertEqual({s["collection"] for s in ed["sources"]}, {"jobs", "jolts"})
        for c in ("jobs", "jolts"): verify_hashes(fz / "build" / c); self.assertTrue(any((fz / "build" / c / "charts").iterdir()))
        self.assertEqual(json.loads((out / "status.json").read_text()), rec)
        self.assertIn(f"url={day}/index.html", (self.public / "questions/test-q/index.html").read_text())    # bare URL -> newest snapshot

    def test_republish_same_day_replaces_that_snapshot_and_keeps_first_time(self):
        a = self.publish(); b = self.publish(STORY + "\nMore.\n", "r2")
        self.assertEqual(a["snapshot_date"], b["snapshot_date"]); self.assertEqual(a["first_published_at"], b["first_published_at"])
        self.assertEqual(editions.snapshots(self.content / "questions/test-q"), [a["snapshot_date"]])
        self.assertIn("More.", (self.public / "questions/test-q" / a["snapshot_date"] / "index.html").read_text())

    def test_rebuild_is_reproducible_and_lists_older_snapshots_in_archive_and_dropdown(self):
        rec = self.publish(); day = rec["snapshot_date"]
        old = "2026-01-05"                                    # a second, earlier snapshot made by copying the frozen folder and re-dating it
        shutil.copytree(self.content / "questions/test-q" / day, self.content / "questions/test-q" / old)
        e = self.content / "questions/test-q" / old / "edition.json"; r = json.loads(e.read_text())
        r.update(snapshot_date=old, published_at="2026-01-05T15:00:00Z", first_published_at="2026-01-05T15:00:00Z"); e.write_text(json.dumps(r))
        res = service.rebuild_site(self.pages, self.public, self.content)
        self.assertEqual(sorted(res["rebuilt"]), [f"test-q/{old}", f"test-q/{day}"])
        before = {p: (self.public / "questions/test-q" / p).read_bytes() for p in (f"{day}/index.html", f"{old}/index.html", f"{day}/status.json", "index.html")}
        service.rebuild_site(self.pages, self.public, self.content)
        for p, b in before.items(): self.assertEqual((self.public / "questions/test-q" / p).read_bytes(), b, p)   # times from edition.json, not the clock
        new = (self.public / "questions/test-q" / day / "index.html").read_text()
        self.assertIn(f'<option value="{old}">January 5, 2026</option>', new); self.assertIn("(latest)", new); self.assertIn('data-edition-section="questions"', new)
        index = json.loads((self.public / "questions/index.json").read_text())["questions"][0]
        self.assertEqual((index["latest"], index["snapshots"]), (day, [day, old]))
        arch = (self.public / "questions/index.html").read_text(); self.assertIn('<a href="test-q/index.html">Does the test pass?</a>', arch); self.assertIn("Current", arch)
        self.assertEqual(res["pruned_assets"], [])                                                       # question pages' assets are not pruned

    def test_newer_build_is_flagged_but_nothing_republishes(self):
        self.publish(); self.assertEqual(service.question_staleness(self.page, content_root=self.content), [])
        rec = self.content / "questions/test-q" / editions.snapshots(self.content / "questions/test-q")[-1] / "edition.json"
        r = json.loads(rec.read_text()); r["sources"][0]["build_id"] = "build-20200101T000000Z-0000"; rec.write_text(json.dumps(r))   # pretend the snapshot used an older build
        stale = service.question_staleness(self.page, content_root=self.content)
        self.assertEqual([s["collection"] for s in stale], [r["sources"][0]["collection"]])


class ReleasesUnchangedTests(unittest.TestCase):
    def test_every_release_edition_rebuilds_byte_identical(self):
        """Rebuild all release editions into a copy of public/ and compare with the files on disk (the release path must not change)."""
        pages, _ = registry.load()
        releases = {k: p for k, p in pages.items() if editions.release_slug(p)}
        if not releases: self.skipTest("no releases")
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t) / "public"; shutil.copytree(REAL / "public", tmp)
            res = service.rebuild_site(releases, tmp)
            self.assertTrue(res["rebuilt"])
            cmp = filecmp.dircmp(REAL / "public/releases", tmp / "releases")
            def walk(c, rel=""):
                self.assertEqual((c.left_only, c.right_only, c.diff_files), ([], [], []), f"{rel}: differs from rebuilt output")
                for n, sub in c.subdirs.items(): walk(sub, f"{rel}/{n}")
            walk(filecmp.dircmp(REAL / "public/releases", tmp / "releases", ignore=[]))
            self.assertEqual(sorted(p.name for p in (REAL / "public/assets").iterdir()), sorted(p.name for p in (tmp / "assets").iterdir()))


if __name__ == "__main__":
    unittest.main()
