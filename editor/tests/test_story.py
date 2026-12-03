import sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor.story import parse, directive_text, Chart, Prose
from editor import assemble, registry


class StoryTests(unittest.TestCase):
    def test_paragraph_two_charts_two_paragraphs(self):
        p = parse("A.\n\n{{chart jobs/x window=12m}}\n\n{{chart jobs/x}}\n\nB.\n\nC.")
        kinds = [type(b).__name__ for b in p.blocks]
        self.assertEqual(kinds, ["Prose", "Chart", "Chart", "Prose"])
        self.assertEqual([c.window for c in p.charts], ["12m", None])
        self.assertEqual([c.occurrence for c in p.charts], ["o1", "o2"])   # same chart twice => distinct occurrences
        self.assertEqual(p.diagnostics, [])

    def test_blank_story_is_valid(self):
        p = parse(""); self.assertEqual(p.blocks, []); self.assertEqual(p.diagnostics, [])

    def test_code_fence_and_indent_are_literal(self):
        p = parse("```\n{{chart jobs/x}}\n```\n\n    {{chart jobs/y}}\n")
        self.assertEqual(p.charts, []); self.assertEqual(p.diagnostics, [])

    def test_malformed_and_inline_directives_are_kept_and_reported(self):
        p = parse("{{chart jobs/x window=}}\n\ntext {{chart jobs/x}}\n\nabove\n{{chart jobs/z}}\nbelow")
        self.assertEqual(p.charts, [])
        self.assertEqual(len(p.diagnostics), 2)                              # malformed + not-on-own-line
        self.assertIn("{{chart jobs/x window=}}", p.blocks[0].text)          # source preserved, not dropped

    def test_roundtrip_text(self):
        self.assertEqual(directive_text("jobs", "a", "12m"), "{{chart jobs/a window=12m}}")
        self.assertEqual(parse(directive_text("jobs", "a")).charts[0].chart_id, "a")

    def test_titles_come_from_the_chart_not_the_section_subhead(self):
        import json, re
        page = registry.load()[0]["jobs"]
        text = "## First *section*\n\n{{chart jobs/a}}\n\n## Second section\n\n{{chart jobs/a show-title}}\n\n{{chart jobs/b}}"
        parsed = parse(text)
        resolved = {c.occurrence: {"status": "built", "spec": {"title": c.chart_id}} for c in parsed.charts}
        page_html = assemble.build_briefing(page, parsed, {"reference_month": "2026-10", "run_id": "r", "build_id": "b"},
                                            resolved, mode="draft", home_href="/", ver="test", png_titles={"b": "Saved title"})
        specs = json.loads(re.search(r'<script id="specs" type="application/json">(.*?)</script>', page_html)[1])
        self.assertEqual([s["png_title"] for s in specs.values()], ["a", "a", "Saved title"])          # chart title or saved rewrite; never the ## subhead
        self.assertEqual(page_html.count("<figcaption><h3>"), 1)
        self.assertIn("<h3>a</h3>", page_html); self.assertNotIn("Second section</h3>", page_html)

    def test_inline_title_override_in_directive(self):
        import json, re
        page = registry.load()[0]["jobs"]
        text = (
            '## Inflation check\n\n'
            '{{chart jobs/a title="Core CPI is running well above target"}}\n\n'
            '{{chart jobs/b window=3y title=\'Share of items rising quickly\'}}\n\n'
            '{{chart jobs/c title=""}}'
        )
        parsed = parse(text)
        self.assertEqual(len(parsed.charts), 2)
        self.assertEqual(parsed.charts[0].title, "Core CPI is running well above target")
        self.assertIsNone(parsed.charts[0].window)
        self.assertEqual(parsed.charts[1].window, "3y")
        self.assertEqual(parsed.charts[1].title, "Share of items rising quickly")
        self.assertEqual(len(parsed.diagnostics), 1)
        self.assertEqual(
            directive_text("jobs", "a", window="3y", title="Core CPI is running well above target"),
            '{{chart jobs/a window=3y title="Core CPI is running well above target"}}',
        )
        resolved = {c.occurrence: {"status": "built", "spec": {"title": "Neutral default"}} for c in parsed.charts}
        page_html = assemble.build_briefing(page, parsed, {"reference_month": "2026-10", "run_id": "r", "build_id": "b"},
                                            resolved, mode="draft", home_href="/", ver="test")
        specs = json.loads(re.search(r'<script id="specs" type="application/json">(.*?)</script>', page_html)[1])
        self.assertEqual(specs["o1"]["title"], "Core CPI is running well above target")
        self.assertEqual(specs["o1"]["png_title"], "Core CPI is running well above target")
        self.assertEqual(specs["o2"]["title"], "Share of items rising quickly")

    def test_prose_html_escaped_and_images_off(self):
        h = assemble.render_prose("<script>x</script> ![i](http://a/b.png) [l](javascript:alert(1))")
        self.assertNotIn("<script>", h); self.assertNotIn("<img", h); self.assertNotIn('href="javascript', h)


class RegistryTests(unittest.TestCase):
    def test_registered_pages_validate(self):
        pages, colls = registry.load(); self.assertIn("jobs", pages); self.assertEqual(pages["jobs"].route, "releases/jobs")

    def test_rejects_duplicate_and_bad_paths(self):
        import tempfile, yaml
        base = {"collections": {"jobs": {}}, "pages": [{"id": "a", "title": "A", "kind": "update", "route": "releases/a", "story": "content/a.md", "collections": ["jobs"]}]}
        def load(cfg):
            with tempfile.TemporaryDirectory() as td:
                f = Path(td) / "p.yml"; f.write_text(yaml.safe_dump(cfg)); return registry.load(f)
        import copy
        dup = copy.deepcopy(base); dup["pages"].append(dict(dup["pages"][0])); self.assertRaises(ValueError, load, dup)
        bad = copy.deepcopy(base); bad["pages"][0]["story"] = "../etc/passwd"; self.assertRaises(ValueError, load, bad)
        bad = copy.deepcopy(base); bad["pages"][0]["route"] = "../x"; self.assertRaises(ValueError, load, bad)


class ParityTests(unittest.TestCase):
    """The browser block scanner (editor/src/blocks.js) must agree with story.py on which lines are chart directives."""
    CASES = ["A.\n\n{{chart jobs/x window=12m}}\n\n{{chart jobs/x}}\n\nB.",
             "```\n{{chart jobs/in-code}}\n```\n\n    {{chart jobs/ind}}\n\n{{chart jobs/ok}}\n",
             "{{chart jobs/x window=}}\n\ntext {{chart jobs/x}}\n\nabove\n{{chart jobs/z}}\nbelow\n\n{{chart jobs/last}}", ""]

    def test_parity(self):
        import json, shutil, subprocess
        if not shutil.which("node"): self.skipTest("node not installed")
        root = Path(__file__).resolve().parents[2]
        js = ("import {scanBlocks} from '%s';" % (root / "editor/src/blocks.js").as_posix()
              + "const c=JSON.parse(process.argv[1]);console.log(JSON.stringify(c.map(t=>scanBlocks(t).filter(b=>b.kind==='chart').map(b=>[b.id,b.window]))))")
        out = json.loads(subprocess.run(["node", "--input-type=module", "-e", js, json.dumps(self.CASES)], capture_output=True, text=True, check=True).stdout)
        for case, got in zip(self.CASES, out):
            want = [[c.chart_id, c.window] for c in parse(case).charts]
            self.assertEqual(got, want, case)


if __name__ == "__main__":
    unittest.main()


class MarkdownExtrasTests(unittest.TestCase):
    """Underline (++text++) and display equations ($$ ... $$) in stories."""
    def test_underline_nests_and_ignores_plain_plus_signs(self):
        out = assemble.render_prose("A ++under *it*++ and 1 ++ 2 ++ 3, c++ code")
        self.assertIn("<u>under <em>it</em></u>", out); self.assertIn("1 ++ 2 ++ 3, c++", out)

    def test_display_equation_renders_mathml_and_reports_mistakes(self):
        out = assemble.render_prose("Before.\n\n$$\n\\text{M}_t = \\frac{H_t}{u_t^{0.4}}\n$$\n\nAfter.\n\n$$ \\bad $$")
        self.assertIn("<mfrac>", out); self.assertIn("<msubsup>", out); self.assertIn("<mtext>M</mtext>", out)
        self.assertIn("Formula error: unsupported command \\bad", out); self.assertIn("<p>Before.</p>", out); self.assertIn("<p>After.</p>", out)
