"""A question's title and answer live as front matter in its story.md (one file per question)."""
import tempfile
import unittest
from pathlib import Path

from editor import frontmatter, questions
from editor.story import parse

TEXT = "---\ntitle: 'Is it: really?'\nanswer: Yes, mostly.\n---\n## Head\n\n{{chart jobs/payrolls}}\n"


class SplitJoinTest(unittest.TestCase):
    def test_round_trip(self):
        meta, body = frontmatter.split(TEXT)
        self.assertEqual(meta, {"title": "Is it: really?", "answer": "Yes, mostly."})
        self.assertTrue(body.startswith("## Head"))
        self.assertEqual(frontmatter.split(frontmatter.join(meta, body)), (meta, body))

    def test_no_front_matter_and_blank_answer(self):
        self.assertEqual(frontmatter.split("## Only body\n"), ({}, "## Only body\n"))
        self.assertNotIn("answer", frontmatter.join({"title": "T", "answer": "  "}, "x"))

    def test_parse_ignores_front_matter_and_keeps_line_numbers(self):
        p = parse(TEXT)
        self.assertEqual(len(p.charts), 1)
        self.assertNotIn("title:", "".join(getattr(b, "text", "") for b in p.blocks))
        self.assertEqual(p.blocks[0].line, 5)

    def test_markdown_rules_are_not_front_matter(self):
        for t in ("---\nJust a rule then text\n", "---\nIntro paragraph.\n---\nMore text.\n"):
            self.assertEqual(frontmatter.split(t), ({}, t)); self.assertEqual(frontmatter.blank_out(t), t)


class RegistryOverlayTest(unittest.TestCase):
    def test_story_wins_and_save_does_not_copy_back(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            questions.save([{"slug": "q", "title": "Old title", "first_published": "2026-11-01", "status": "current", "order": 1,
                             "summary": None, "answer": "Old answer.", "href": None}], root)
            (root / "questions/q").mkdir(parents=True)
            (root / "questions/q/story.md").write_text(frontmatter.join({"title": "New title", "answer": "New answer."}, "Body\n"))
            e = questions.load(root)[0]
            self.assertEqual((e["title"], e["answer"]), ("New title", "New answer."))
            questions.save(questions.load(root), root)
            raw = (root / "questions/questions.yml").read_text()
            self.assertNotIn("title:", raw); self.assertNotIn("answer:", raw)
            questions.set_answer("q", "Changed.", root)
            self.assertIn("answer: Changed.", (root / "questions/q/story.md").read_text())
            self.assertTrue((root / "questions/q/story.md").read_text().endswith("Body\n"))


if __name__ == "__main__":
    unittest.main()
