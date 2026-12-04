"""Unit tests for the unified release orchestrator (`editor/release.py`)."""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import release


class ReleaseOrchestratorTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        (self.root / "public").mkdir()

    def tearDown(self):
        self._tmp.cleanup()

    def test_jobs_wait_retries_partial_and_writes_multiline_latest_txt(self):
        calls = []

        def fake_run_step(name, cmd, env, log_path, dry_run=False):
            calls.append((name, cmd))
            if name.startswith("1. Refresh data"):
                attempt = sum(1 for n, _ in calls if n.startswith("1. Refresh data"))
                if attempt == 1:
                    return 0, "Run run-20261204T133000Z-aaaa status: partial\n"
                return 0, "Run run-20261204T133100Z-bbbb status: complete\n"
            if name == "1b. Fetch CES revisions":
                # Simulate NSA stale warning (exit 1) with usable SA revisions
                return 1, "Revisions run revrun-20261204T133110Z-cccc status: stale\n"
            if name == "2. Build charts (offline)":
                return 0, "Build: build-20261204T133120Z-dddd\njobs-prime-age: built\n"
            return 0, ""

        with mock.patch.object(release, "ROOT", self.root), \
             mock.patch.object(release, "load_env", return_value={"BLS_KEY": "test"}), \
             mock.patch.object(release, "_run_step", side_effect=fake_run_step), \
             mock.patch.object(release.time, "sleep") as sleep_mock:
            rc = release.run_release(
                "jobs", "2026-11",
                skip_preview=True, wait=True, wait_minutes=2, wait_interval=1,
            )

        self.assertEqual(rc, 0)
        sleep_mock.assert_called_once_with(1)
        # build.R must receive --aux-run even when revisions exited 1 with status: stale
        build_cmds = [cmd for name, cmd in calls if name == "2. Build charts (offline)"]
        self.assertEqual(len(build_cmds), 1)
        self.assertIn("--aux-run", build_cmds[0])
        self.assertIn("revrun-20261204T133110Z-cccc", build_cmds[0])
        # Automatic downstream steps ran
        step_names = [name for name, _ in calls]
        self.assertIn("3c. Publish graphics", step_names)
        self.assertIn("5a. Update labor-market artifact", step_names)
        self.assertIn("5a'. Publish labor-market", step_names)
        self.assertIn("5c. Refresh stale questions", step_names)
        # latest.txt uses multiline format expected by release_flatfiles.sh
        latest = (self.root / "collections/jobs/work/latest.txt").read_text()
        self.assertIn("reference_month=2026-11\n", latest)
        self.assertIn("run=run-20261204T133100Z-bbbb\n", latest)
        self.assertIn("status=complete\n", latest)

    def test_jobs_partial_without_wait_stops_before_publish(self):
        calls = []

        def fake_run_step(name, cmd, env, log_path, dry_run=False):
            calls.append(name)
            return 0, "Run run-20261204T133000Z-aaaa status: partial\n"

        with mock.patch.object(release, "ROOT", self.root), \
             mock.patch.object(release, "load_env", return_value={"BLS_KEY": "test"}), \
             mock.patch.object(release, "_run_step", side_effect=fake_run_step):
            rc = release.run_release("jobs", "2026-11", skip_preview=True, wait=False)

        self.assertEqual(rc, 1)
        self.assertEqual(calls, ["1. Refresh data"])


if __name__ == "__main__":
    unittest.main()
