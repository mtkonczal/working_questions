"""scripts/release_stages.py: what gets committed and pushed, and what stops it. Uses a throwaway git repository."""
import contextlib, io, subprocess, sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import release_stages as S


class Push(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.root = Path(t.name) / "repo"; bare = Path(t.name) / "origin.git"
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(bare)], check=True); subprocess.run(["git", "clone", "-q", str(bare), str(self.root)], check=True, capture_output=True)
        for k, v in (("user.name", "t"), ("user.email", "t@t.test")): self.g("config", k, v)
        for f in ("public/index.html", "content/releases/pce/story.md", "content/releases/gdp/story.md", "content/questions/q/story.md"): self.write(f, "old")
        self.g("checkout", "-q", "-B", "main"); self.g("add", "-A"); self.g("commit", "-qm", "start"); self.g("push", "-q", "origin", "main")
        for p in (mock.patch.object(S, "ROOT", self.root), mock.patch.object(S, "STATES", self.root / ".git/states")): p.start(); self.addCleanup(p.stop)

    def g(self, *a): return subprocess.run(["git", *a], cwd=self.root, check=True, capture_output=True, text=True).stdout

    def write(self, f, text): (self.root / f).parent.mkdir(parents=True, exist_ok=True); (self.root / f).write_text(text)

    def open(self, c, stage="charts", **kw):
        self.write(f"content/releases/{c}/story.md", "new"); self.write("public/index.html", c)
        s = {"key": f"{c}-2026-11", "stage": stage, "collection": c, "period": "2026-11", "page": c, "paths": ["public", "content/questions", f"content/releases/{c}"],
             "dirty_before": [], "unpublished": None, "started": f"2026-12-23T13:3{len(c)}:00Z", **kw}
        S.save(s); return s

    def quiet(self, fn, *a):
        with contextlib.redirect_stdout(io.StringIO()) as out: rc = fn(*a)
        return rc, out.getvalue()

    def pushed(self): return self.g("show", "--name-only", "--format=", "origin/main").split()

    def test_pushes_the_release_and_leaves_a_question_draft_alone(self):
        self.open("pce", "ready"); self.write("content/questions/q/story.md", "half-written"); self.write("notes.txt", "mine")
        rc, out = self.quiet(S.push_open)
        self.assertEqual(rc, 0, out); self.assertEqual(sorted(self.pushed()), ["content/releases/pce/story.md", "public/index.html"])
        self.assertEqual(S.states()[0]["stage"], "live"); self.assertIn("content/questions/q/story.md", out)

    def test_two_open_releases_go_out_together(self):
        self.open("pce", "ready"); g = self.open("gdp")
        before = self.g("rev-parse", "origin/main")
        rc, out = self.quiet(S.push_open); self.assertEqual(rc, 0); self.assertIn("Ready, not pushed", out); self.assertEqual(self.g("rev-parse", "origin/main"), before)
        S.save({**g, "stage": "ready"}); self.quiet(S.push_open)
        self.assertIn("content/releases/gdp/story.md", self.pushed()); self.assertIn("content/releases/pce/story.md", self.pushed())

    def test_refuses_when_other_work_or_origin_is_in_the_way(self):
        self.open("pce", "ready", dirty_before=["public/index.html"]); rc, out = self.quiet(S.push_open); self.assertEqual(rc, 1); self.assertIn("before the release began", out)
        self.open("pce", "ready"); other = self.root.parent / "other"
        subprocess.run(["git", "clone", "-q", str(self.root.parent / "origin.git"), str(other)], check=True, capture_output=True)
        for c in (["config", "user.name", "o"], ["config", "user.email", "o@o.test"], ["commit", "-q", "--allow-empty", "-m", "x"], ["push", "-q", "origin", "HEAD:main"]): subprocess.run(["git", *c], cwd=other, check=True, capture_output=True)
        rc, out = self.quiet(S.push_open); self.assertEqual(rc, 4); self.assertIn("behind", out)

    def test_an_abandoned_release_does_not_block_the_next(self):
        self.open("gdp"); self.g("checkout", "--", "."); self.assertEqual(S.open_states(), []); self.assertEqual(S.states(collection="gdp")[0]["stage"], "closed")

    def test_files_another_open_release_wrote_are_not_foreign(self):
        self.open("pce"); self.write("content/releases/gdp/story.md", "mine")
        self.assertEqual(S.foreign(["public", "content/releases/gdp"]), ["content/releases/gdp/story.md"])

    def test_fallback_respects_a_data_stop_and_ignores_a_text_stop(self):
        s = self.open("pce")
        with mock.patch.object(S, "review", return_value={"data": ["Lab failed"], "text": []}):
            rc, out = self.quiet(S._fallback, s["key"]); self.assertEqual(rc, 7); self.assertEqual(S.states()[0]["stage"], "charts")
            S.save({**s, "approved": {"reasons": ["Lab failed"]}}); self.assertEqual(self.quiet(S._fallback, s["key"])[0], 0)
        self.assertEqual(S.states()[0]["stage"], "charts-live")

    def test_approval_covers_only_the_reasons_shown(self):
        self.assertEqual(S.unapproved({"approved": {"reasons": ["a"]}}, ["a", "b"]), ["b"])


if __name__ == "__main__": unittest.main()
