"""Changes panel backend: porcelain parsing, comparison points (published editions and commits) and real git word diffs."""
import subprocess
import tempfile
import unittest
from pathlib import Path

from editor import history
from editor.registry import Page


def git(root, *a):
    subprocess.run(["git", *a], cwd=root, check=True, capture_output=True,
                   env={"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.invalid", "GIT_COMMITTER_NAME": "t",
                        "GIT_COMMITTER_EMAIL": "t@example.invalid", "PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin",
                        "HOME": str(root)})


class ParseTest(unittest.TestCase):
    def test_tokens_and_newline_sides(self):
        out = "diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1,3 +1,3 @@\n Unemployment was \n-4.3%\n+4.4%\n  in October.\n~\n+New line.\n~\n-Gone line.\n~\n"
        segs = history.parse_word_diff(out)
        self.assertEqual([(s["type"], s.get("text", s.get("side"))) for s in segs], [
            ("context", "Unemployment was "), ("del", "4.3%"), ("add", "4.4%"), ("context", " in October."), ("newline", "common"),
            ("add", "New line."), ("newline", "add"), ("del", "Gone line."), ("newline", "del")])
        self.assertEqual(history._counts(segs), {"added": 3, "removed": 3, "hunks": 2})

    def test_markup_like_text_is_literal(self):
        segs = history.parse_word_diff("@@ -1 +1 @@\n a [-b-] {+c+}\n~\n")
        self.assertEqual(segs[0], {"type": "context", "text": "a [-b-] {+c+}"})

    def test_empty(self):
        self.assertEqual(history.parse_word_diff(""), [])


class RepoTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.root = Path(self.tmp.name)
        git(self.root, "init", "-q")
        self.qdir = self.root / "content/questions/jobs-q"; self.qdir.mkdir(parents=True)
        self.page = Page(id="jobs-q", title="Q", kind="question", route="questions/jobs-q", story="content/questions/jobs-q/story.md",
                         collections=("jobs",), root=self.root)

    def tearDown(self): self.tmp.cleanup()

    def test_published_default_and_commit_diff(self):
        story = self.qdir / "story.md"
        story.write_text("Payrolls rose 50,000.\n"); git(self.root, "add", "."); git(self.root, "commit", "-qm", "first")
        snap = self.qdir / "2026-11-22"; snap.mkdir(); (snap / "edition.json").write_text("{}"); (snap / "story.md").write_text("Payrolls rose 40,000.\n")
        story.write_text("Payrolls rose 64,000.\n")

        srcs = history.sources(self.page)
        self.assertEqual([s["kind"] for s in srcs], ["published", "commit"])
        self.assertEqual(history.default_source(srcs)["id"], "pub:2026-11-22")

        segs, c = history.word_diff(self.page, srcs[0])
        self.assertIn({"type": "del", "text": "40,000."}, segs); self.assertIn({"type": "add", "text": "64,000."}, segs)
        self.assertEqual(c["hunks"], 1)
        self.assertEqual(history.old_text(self.page, srcs[1]), "Payrolls rose 50,000.\n")

    def test_identical_and_renamed(self):
        old = self.root / "content/updates/jobs-q"; old.mkdir(parents=True)
        (old / "story.md").write_text("Same text.\n"); git(self.root, "add", "."); git(self.root, "commit", "-qm", "old path")
        git(self.root, "mv", "content/updates/jobs-q/story.md", "content/questions/jobs-q/story.md"); git(self.root, "commit", "-qm", "move")
        srcs = history.sources(self.page)
        self.assertEqual(len(srcs), 2)                                  # --follow reaches the commit before the rename
        segs, c = history.word_diff(self.page, srcs[-1])
        self.assertEqual(c, {"added": 0, "removed": 0, "hunks": 0}); self.assertEqual(segs[0]["text"], "Same text.")


if __name__ == "__main__":
    unittest.main()
