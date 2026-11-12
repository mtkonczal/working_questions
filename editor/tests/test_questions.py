"""Question pages: dated snapshots over several collections, the registry (questions.yml + CLI), the archive, staleness, and the guarantee that
release editions still rebuild byte-for-byte. The snapshot tests use the committed frozen builds under content/releases/ (jobs 2026-10, jolts 2026-09),
so they run on a fresh clone; none of them needs the gitignored work/builds."""
import filecmp, json, shutil, sys, tempfile, unittest
from unittest import mock
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble, editions, questions, registry, service
from editor.adapters.base import BuildError, BuildRef, verify_hashes

REAL = Path(__file__).resolve().parents[2]


def frozen_ref(release, month):
    """A BuildRef over a committed frozen edition's build/ folder (what rebuild-site does), never over the gitignored work/builds."""
    fz = REAL / "content/releases" / release / month; rec = json.loads((fz / "edition.json").read_text())
    ref = BuildRef(rec["build_id"], rec["run_id"], rec["reference_month"], rec.get("built_at", ""), edition_id=rec.get("edition_id"), retrieved_at=rec.get("retrieved_at"), dir=str(fz / "build"))
    ref.edition = str(fz / "headlines.yml") if (fz / "headlines.yml").is_file() else None
    ref.rehearsal = False; ref.preview_only = False
    return ref


def frozen_builds():
    return {"jobs": frozen_ref("jobs", "2026-10"), "jolts": frozen_ref("jolts", "2026-09")}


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
        self.refs = frozen_builds()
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

    def _latest(self, **kw):
        """What the adapters would report as the newest eligible build, without touching work/builds."""
        def make(c):
            r = frozen_ref(*{"jobs": ("jobs", "2026-10"), "jolts": ("jolts", "2026-09")}[c])
            for k, v in kw.get(c, {}).items(): setattr(r, k, v)
            return r
        return {c: mock.patch.object(service.ADAPTERS[c], "select_build", lambda root, notes, c=c: make(c)) for c in ("jobs", "jolts")}

    def test_newer_build_is_flagged_but_nothing_republishes(self):
        self.publish()
        ps = self._latest(); [p.start() for p in ps.values()]; self.addCleanup(lambda: [p.stop() for p in ps.values()])
        self.assertEqual(service.question_staleness(self.page, content_root=self.content), [])            # same build: not stale
        for p in ps.values(): p.stop()
        ps = self._latest(jobs={"build_id": "build-20300101T000000Z-aaaa"}); [p.start() for p in ps.values()]; self.addCleanup(lambda: [p.stop() for p in ps.values()])
        stale = service.question_staleness(self.page, content_root=self.content)
        self.assertEqual([s["collection"] for s in stale], ["jobs"])
        self.assertEqual(editions.snapshots(self.content / "questions/test-q"), [service.today_snapshot_date()])   # flagged only: no new snapshot appeared

    def test_a_rehearsal_or_draft_only_build_is_never_newer_data(self):
        self.publish()
        for flag in ("rehearsal", "preview_only"):
            ps = self._latest(jobs={"build_id": "build-20300101T000000Z-bbbb", flag: True}); [p.start() for p in ps.values()]
            try: self.assertEqual(service.question_staleness(self.page, content_root=self.content), [], flag)
            finally: [p.stop() for p in ps.values()]


class HomepageGuardTests(unittest.TestCase):
    def test_the_real_registry_keeps_every_baked_homepage_question_current(self):
        """The homepage list comes from questions.yml once it has a current question; a baked question missing from it would silently vanish."""
        baked = questions.baked_titles(REAL / "public")
        self.assertEqual(len(baked), 5, "public/index.html should print the five homepage questions")
        entries = questions.load()
        self.assertEqual(questions.homepage_warnings(entries, REAL / "public"), [])
        self.assertEqual([e["title"] for e in questions.current(entries)][:5], baked, "current questions start with the baked five, in the baked order")

    def test_the_guard_warns_when_a_baked_question_is_not_current(self):
        with tempfile.TemporaryDirectory() as t:
            pub = Path(t); (pub / "index.html").write_text('<ul class="question-list"><li>First?</li><li>Second &amp; third?</li></ul>')
            es = [{"slug": "a", "title": "First?", "first_published": "2026-11-11", "status": "current", "order": 1, "summary": None}]
            w = questions.homepage_warnings(es, pub); self.assertEqual(len(w), 1); self.assertIn("Second & third?", w[0])
            self.assertEqual(questions.homepage_warnings([], pub), [])          # an empty registry leaves the baked list in charge: nothing to warn about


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
