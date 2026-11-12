"""Editor state for multi-collection question pages: the 'new data' notice tracks every collection (a new build of the SECOND collection must raise it),
and a collection with no eligible build is named. Uses mocks; touches only a throwaway state file."""
import sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import registry, server, service
from editor.adapters.base import BuildError, BuildRef

PAGES = """
collections: {jobs: {adapter: jobs}, jolts: {}}
pages:
  - {id: zz-state-test, title: T, kind: question, route: questions/zz-state-test, story: content/questions/zz-state-test/story.md, collections: [jobs, jolts]}
  - {id: zz-state-rel, title: R, kind: update, route: releases/zz-state-rel, story: content/releases/zz-state-rel/story.md, collections: [jolts]}
"""


def ref(build, month): return BuildRef(f"build-20260101T0000{build:02d}Z-aaaa", "run-20260101T000000Z-aaaa", month, "2026-01-01T00:00:00Z")


class StateTests(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory(); (Path(self.t.name) / "p.yml").write_text(PAGES)
        self.pages, _ = registry.load(Path(self.t.name) / "p.yml", Path(self.t.name))
        self.st = server.State(0, pages=self.pages)
    def tearDown(self):
        for pid in self.pages: (server.WORK / "state" / f"{pid}.json").unlink(missing_ok=True)
        self.t.cleanup()

    def test_notice_fires_when_only_the_second_collection_has_a_new_build(self):
        page = self.pages["zz-state-test"]
        a = {"jobs": ref(1, "2026-10"), "jolts": ref(2, "2026-09")}
        self.assertIsNone(self.st.change_notice(page, a))                                 # first open records silently
        self.assertIsNone(self.st.change_notice(page, a))                                 # nothing changed
        b = {"jobs": a["jobs"], "jolts": ref(3, "2026-09")}                                # only collection #2 rebuilt
        n = self.st.change_notice(page, b)
        self.assertIsNotNone(n); self.assertEqual(n["collection"], "jolts"); self.assertTrue(n["same_month"]); self.assertIn("jolts", n["message"])
        self.assertEqual(self.st.change_notice(page, b)["collection"], "jolts")           # still raised until acknowledged
        self.st.ack(page, b); self.assertIsNone(self.st.change_notice(page, b))
        c = {"jobs": ref(4, "2026-11"), "jolts": b["jolts"]}                               # and a new month of collection #1 is a different notice
        n = self.st.change_notice(page, c); self.assertEqual((n["collection"], n["same_month"]), ("jobs", False))

    def test_a_release_page_keeps_the_old_notice_shape_and_reads_old_state_files(self):
        page = self.pages["zz-state-rel"]; p = self.st._seen_path(page); p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text('{"build_id": "%s", "reference_month": "2026-09"}' % ref(2, "2026-09").build_id)       # the pre-change file format
        self.assertIsNone(self.st.change_notice(page, {"jolts": ref(2, "2026-09")}))
        n = self.st.change_notice(page, {"jolts": ref(5, "2026-10")}); self.assertFalse(n["same_month"]); self.assertNotIn("jolts:", n["message"])   # one collection: no prefix

    def test_pin_names_the_collection_without_an_eligible_build(self):
        page = self.pages["zz-state-test"]
        with mock.patch.object(service.ADAPTERS["jobs"], "resolve_build", return_value=ref(1, "2026-10")), \
             mock.patch.object(service.ADAPTERS["jolts"], "resolve_build", side_effect=BuildError("no eligible jolts build found: x")):
            self.assertEqual(self.st.pin(page, refresh=True), {})
        self.assertEqual(list(self.st.pin_errors[page.id]), ["jolts"]); self.assertTrue(self.st.pin_errors[page.id]["jolts"].startswith("jolts: "))
        with mock.patch.object(service.ADAPTERS["jobs"], "resolve_build", return_value=ref(1, "2026-10")), \
             mock.patch.object(service.ADAPTERS["jolts"], "resolve_build", return_value=ref(2, "2026-09")):
            self.assertEqual(set(self.st.pin(page, refresh=True)), {"jobs", "jolts"})
        self.assertEqual(self.st.pin_errors[page.id], {})

    def test_the_snapshot_date_helper_is_the_one_clock(self):
        stamp = "2026-11-12T03:30:00Z"                                                     # 22:30 on Nov 11 in New York
        with mock.patch.object(service, "utc_now", return_value=stamp):
            self.assertEqual(service.today_snapshot_date(), "2026-11-11"); self.assertEqual(service.snapshot_date(stamp), "2026-11-11")


if __name__ == "__main__":
    unittest.main()
