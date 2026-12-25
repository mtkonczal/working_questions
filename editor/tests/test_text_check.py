"""scripts/text_check.py: which numbers in a writeup the new data support, and what stops a release."""
import csv, json, sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import text_check as T


class Checks(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.build = Path(t.name)
        self.chart("u", ["date", "unrate_pct"], [["2025-11-01", 4.5], ["2026-09-01", 4.18], ["2026-10-01", 4.14], ["2026-11-01", 4.03]], "percent", {"unrate_pct": 4.03})
        self.chart("p", ["date", "jobs_thousands", "trend_thousands"], [["2026-10-01", 165, 200], ["2026-11-01", -6, 210]], "thousands of jobs", {"revision_k": -78, "share_since_base": 0.9171})
        self.chart("i", ["date", "level"], [["2026-10-01", 260.0], ["2026-11-01", 268.42]], "index, 1973 = 100", {})
        self.charts = T.load_charts(self.build)

    def chart(self, cid, head, rows, units, summary):
        d = self.build / "charts" / cid; d.mkdir(parents=True)
        with (d / "data.csv").open("w") as f: csv.writer(f).writerows([head, *rows])
        (d / "metadata.json").write_text(json.dumps({"units": units, "summary": summary})); (d / "spec.json").write_text("{}")

    def status(self, prose, chart="u", **kw):
        return [(r["number"], r["status"]) for r in T.check_numbers(f"{prose}\n\n{{{{chart jobs/{chart}}}}}\n", self.charts, **kw)]

    def test_new_named_old_and_unknown_numbers(self):
        self.assertEqual(self.status("Unemployment fell from 4.1% in October to 4.0%."), [("4.1%", "dated"), ("4.0%", "latest")])
        self.assertEqual(self.status("Unemployment is 4.1%."), [("4.1%", "STALE")])
        self.assertEqual(self.status("Unemployment is 7.7%."), [("7.7%", "UNKNOWN")])
        self.assertEqual(self.status("Unemployment fell 0.1 points."), [("0.1 points", "latest")])

    def test_units(self):
        self.assertEqual(self.status("Employers cut 6,000 jobs, and revisions took off 78,000. Women got 92% of them.", "p"), [("6,000", "latest"), ("78,000", "latest"), ("92%", "latest")])
        self.assertEqual(self.status("Productivity is up 168%.", "i"), [("168%", "latest")])
        self.assertEqual(self.status("It has been 12 months, for ages 25 to 54, in 2026."), [])            # not claims about the data

    def test_a_sentence_nobody_touched_about_last_month_is_stale_even_when_true(self):
        s = "Employers added 165,000 jobs in October."
        self.assertEqual(self.status(s, "p", before=s), [("October", "STALE")]); self.assertEqual(self.status(s, "p"), [("165,000", "dated")])
        self.assertEqual(self.status("It was 4.5% in November 2025.", before="It was 4.5% in November 2025."), [("4.5%", "dated")])

    def test_a_short_number_from_another_section_needs_confirming_there(self):
        text = "Jobs fell while unemployment was 4.0%.\n\n{{chart jobs/p}}\n"
        self.assertEqual(T.check_numbers(text, self.charts)[0]["status"], "UNKNOWN")
        self.assertEqual({r["status"] for r in T.check_numbers("Unemployment was 4.0%.\n\n{{chart jobs/u}}\n\n## Jobs\n\n" + text, self.charts)}, {"latest"})

    def test_sources_are_recomputed(self):
        src = [{"quote": "about {n} below trend", "chart": "p", "column": "jobs_thousands", "minus": "trend_thousands"}]
        self.assertEqual(self.status("Jobs are about 216,000 below trend.", "p", sources=src), [("216,000", "source")])
        self.assertEqual(self.status("Jobs are about 35,000 below trend.", "p", sources=src), [("35,000", "STALE")])
        self.assertEqual(self.status("The goal is 2%.", sources=[{"quote": "The goal is {n}", "note": "the Fed's target"}]), [("2%", "source")])

    def test_stops(self):
        before = "## Jobs grew\n\nJobs rose 165,000 in October because of hiring.\n"
        self.assertEqual(T.text_stops("## Jobs grew\n\nJobs rose 20,000 in November because of hiring.\n", before), [])
        out = T.text_stops("## Jobs fell\n\nJobs fell because of tariffs.\n", before)
        self.assertEqual([o.split(":")[0] for o in out], ["New or changed heading", "New explanation"])

    def test_a_headline_move_is_judged_against_its_own_history(self):
        rows = [[f"{2020 + m // 12}-{m % 12 + 1:02d}-01", 4 + 0.1 * (m % 2)] for m in range(24, 82)]
        self.chart("h", ["date", "x"], rows + [["2026-11-01", 5.0]], "percent", {})
        r = T.headline_moves([{"label": "X", "chart": "h", "column": "x"}, {"label": "Y", "chart": "gone", "column": "x"}], T.load_charts(self.build))
        self.assertTrue(r[0]["large"]); self.assertIn("missing", r[1]["error"])

    def test_every_headline_in_the_release_graph_exists_in_the_published_build(self):
        import yaml
        root = Path(__file__).resolve().parents[2]
        for name, spec in yaml.safe_load((root / "collections/dependencies.yml").read_text()).items():
            if spec.get("headlines"):
                build = sorted((root / "content/releases" / name).glob("20*/build"))[-1]
                bad = [r for r in T.headline_moves(spec["headlines"], T.load_charts(build), spec["frequency"] == "quarterly") if r.get("error")]
                self.assertEqual(bad, [], name)


if __name__ == "__main__": unittest.main()
