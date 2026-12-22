"""CPI collection: rollover keeps section order and chart IDs but blanks prose; the same month preserves edits across rebuilds; a rehearsal
build previews but cannot be published; the cpi page is registered with its own library title."""
import json, sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import registry, service
from editor.adapters import cpi, jobs

REAL = Path(__file__).resolve().parents[2]
PAGES = """
collections: {cpi: {adapter: cpi}}
pages:
  - {id: cpi, title: CPI briefing, kind: update, route: releases/cpi, story: content/releases/cpi/story.md, collections: [cpi], library_title: All CPI graphics}
"""


def ref(month, build="build-20261109T000000Z-aaaa", rehearsal=False):
    r = jobs.BuildRef(build, "run-20261109T000000Z-bbbb", month, "2026-11-09T00:00:00Z"); r.rehearsal = rehearsal; return r


class Rollover(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory(); self.root = Path(self.t.name)
        (self.root / "editor").mkdir(); (self.root / "editor/pages.yml").write_text(PAGES)
        pages, _ = registry.load(self.root / "editor/pages.yml", root=self.root); self.page = pages["cpi"]

    def tearDown(self): self.t.cleanup()

    def test_seed_then_preserve_then_roll(self):
        a = service.rollover_story(self.page, ref("2026-09", rehearsal=True), ["cpi-core-momentum", "cpi-onion-headline"])
        self.assertEqual(a["action"], "seeded")
        story = self.page.story_path
        story.write_text("# Inflation\n\n{{chart cpi/cpi-core-momentum window=1y}}\n\nCore slowed. My September take.\n\n## Drivers\n\n{{chart cpi/cpi-onion-headline}}\n\nEnergy did it.\n")
        again = service.rollover_story(self.page, ref("2026-09", build="build-20261109T010000Z-cccc"), [])   # a REBUILD of the same edition
        self.assertEqual(again["action"], "preserved"); self.assertIn("My September take.", story.read_text())
        out = service.rollover_story(self.page, ref("2026-10", build="build-20261110T120000Z-dddd"), [])
        self.assertEqual(out["action"], "rolled")
        new = story.read_text()
        self.assertEqual([l for l in new.split("\n") if l.strip()], ["# Inflation", "{{chart cpi/cpi-core-momentum window=1y}}", "## Drivers", "{{chart cpi/cpi-onion-headline}}"])
        self.assertNotIn("September", new); self.assertNotIn("Energy did it", new)       # assessment and captions start blank
        arch = self.root / "content/releases/cpi/archive/story-2026-09.md"
        self.assertIn("My September take.", arch.read_text())                            # nothing is lost
        self.assertEqual(json.loads((self.page.story_path.parent / "edition.json").read_text())["reference_month"], "2026-10")
        story.write_text(new + "\nOctober prose.\n")
        self.assertEqual(service.rollover_story(self.page, ref("2026-10", build="build-20261110T130000Z-eeee"), [])["action"], "preserved")
        self.assertIn("October prose.", story.read_text())

    def test_archive_never_overwritten(self):
        service.rollover_story(self.page, ref("2026-09"), ["cpi-core-momentum"])
        self.page.story_path.write_text("first\n\n{{chart cpi/cpi-core-momentum}}\n")
        service.rollover_story(self.page, ref("2026-10"), [])
        (self.page.story_path.parent / "edition.json").write_text(json.dumps({"reference_month": "2026-09"}))   # force the same tag again
        self.page.story_path.write_text("second\n\n{{chart cpi/cpi-core-momentum}}\n")
        service.rollover_story(self.page, ref("2026-10", build="build-20261110T120000Z-dddd"), [])
        arch = self.page.story_path.parent / "archive"
        self.assertEqual(sorted(p.name for p in arch.iterdir()), ["story-2026-09-2.md", "story-2026-09.md"])


class Registered(unittest.TestCase):
    def test_real_registry_has_cpi_with_library_title(self):
        pages, colls = registry.load()
        self.assertIn("cpi", pages); self.assertEqual(pages["cpi"].library_title, "All CPI graphics"); self.assertEqual(pages["cpi"].collections, ("cpi",))
        self.assertEqual(pages["jobs"].library_title, "All graphics")                    # jobs is unchanged

    def test_rehearsal_cannot_be_published(self):
        pages, _ = registry.load(); page = pages["cpi"]
        with self.assertRaises(jobs.BuildError) as cm:
            service.publish(page, "{{chart cpi/cpi-core-momentum}}\n", {"cpi": ref("2026-09", rehearsal=True)}, "rev", Path(tempfile.mkdtemp()), Path(tempfile.mkdtemp()))
        self.assertIn("REHEARSAL", str(cm.exception))


class KnownGapDraft(unittest.TestCase):
    def test_known_annual_gap_can_be_edited_but_not_published(self):
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            b = root / "collections/cpi/work/builds/build-20261110T140151Z-4344"; b.mkdir(parents=True)
            r = root / "collections/cpi/data/runs/run-20261110T133246Z-19a4"; r.mkdir(parents=True)
            (root / "collections/cpi/config.yml").write_text('known_gaps:\n  index_months: ["2025-10-01"]\n')
            (b / "manifest.json").write_text(json.dumps({"build_id": b.name, "run_id": r.name, "run_status": "stale"}))
            run = {"reference_month": "2026-10", "status": "stale", "inputs": [
                {"input": k, "required": True, "present": k != "effect_12m_nsa"}
                for k in ["index_sa", "index_nsa", "weight_1m", "effect_1m_sa", "effect_12m_nsa"]]}
            (r / "manifest.json").write_text(json.dumps(run))
            with patch.object(cpi.ADAPTER, "verify_hashes"):
                draft = cpi.validate_build(b.name, root)
                self.assertTrue(draft.preview_only)
                self.assertIn("DRAFT ONLY", draft.notes[0])
                page = registry.load()[0]["cpi"]
                with self.assertRaisesRegex(jobs.BuildError, "DRAFT ONLY"):
                    service.publish(page, "", {"cpi": draft}, "rev", root / "stage", root / "public")
                checks = ["T6 relative importance", "T7 relative importance", "T6 1-month percent change",
                          "T7 12-month percent change", "T6 effect on all items", "T7 effect on all items",
                          "T6 median standard error", "T7 median standard error"]
                review = {"run_id": r.name, "reference_month": "2026-10", "all_items_ri_ok": True,
                          "reconciliation": {"mismatches": [], "summary": [
                              {"check": k, "n": 0 if k == "T7 effect on all items" else 10,
                               "pass": k != "T7 effect on all items"} for k in checks]}}
                (b / "review.json").write_text(json.dumps(review))
                self.assertFalse(cpi.validate_build(b.name, root).preview_only)
                review["reconciliation"]["summary"][0]["pass"] = False
                (b / "review.json").write_text(json.dumps(review))
                self.assertTrue(cpi.validate_build(b.name, root).preview_only)
                # A missing current-month input still fails, as does an unknown gap.
                run["inputs"][0]["present"] = False
                (r / "manifest.json").write_text(json.dumps(run))
                with self.assertRaises(jobs.BuildError): cpi.validate_build(b.name, root)
                run["inputs"][0]["present"] = True; run["reference_month"] = "2026-11"
                (r / "manifest.json").write_text(json.dumps(run))
                with self.assertRaises(jobs.BuildError): cpi.validate_build(b.name, root)


class RealBuild(unittest.TestCase):
    def setUp(self):
        try: self.ref = cpi.resolve_build()
        except jobs.BuildError: self.skipTest("no saved CPI build")

    def test_resolves_and_flags_rehearsal(self):
        self.assertRegex(self.ref.reference_month, r"^\d{4}-\d{2}$")
        if self.ref.rehearsal: self.assertTrue(any("REHEARSAL" in n for n in self.ref.notes))

    def test_briefing_and_library_match(self):
        pages, _ = registry.load(); page = pages["cpi"]
        out = Path(tempfile.mkdtemp())
        s = service.render_files(page, service.read_story(page), out)
        self.assertEqual(s["errors"], [])
        idx, lib = (out / "index.html").read_text(), (out / "library.html").read_text()
        self.assertIn("All CPI graphics", idx); self.assertIn("All CPI graphics", lib)
        import re
        def specs(h): return json.loads(re.search(r'<script id="specs" type="application/json">(.*?)</script>', h, re.S).group(1).replace("<\\/", "</"))
        si, sl = specs(idx), specs(lib)
        for occ, sp in si.items():                      # every briefing figure is the SAME frozen spec as on the full page (same build)
            key = "data" if "data" in sp else "baskets"
            self.assertIn(key, sp, sp["id"])
            self.assertEqual(sp[key], sl[sp["id"]][key], sp["id"])


if __name__ == "__main__":
    unittest.main()
