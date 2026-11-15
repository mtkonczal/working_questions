"""Every assets/<hash>/ a published page references exists on disk, in the real public/ tree (releases, questions, lab), and rebuild-site repoints Lab pages at the
current assets before it prunes the old ones (a Lab page used to lose its theme when the shared assets changed)."""
import re, shutil, sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from editor import assemble, lab, registry, service

ROOT = Path(__file__).resolve().parents[2]
REF = re.compile(r"assets/([0-9a-f]{10})/")


def missing_refs(public: Path) -> list:
    out = []
    for f in sorted(public.rglob("*.html")):
        if "assets" in f.relative_to(public).parts[:1]: continue
        for h in sorted(set(REF.findall(f.read_text()))):
            if not (public / "assets" / h).is_dir(): out.append(f"{f.relative_to(public)} -> assets/{h}/")
    return out


class AssetReferenceTests(unittest.TestCase):
    def test_every_asset_hash_referenced_by_a_published_page_exists(self):
        self.assertEqual(missing_refs(ROOT / "public"), [])
        pages = list((ROOT / "public").rglob("index.html")); self.assertTrue(any("/lab/" in str(p) for p in pages) and any("/questions/" in str(p) for p in pages) and any("/releases/" in str(p) for p in pages))

    def test_rebuild_site_repoints_lab_pages_and_keeps_their_assets(self):
        with tempfile.TemporaryDirectory() as t:
            pub = Path(t) / "public"; shutil.copytree(ROOT / "public", pub)
            for f in (pub / "lab").rglob("index.html"):                       # make every Lab page point at a hash that does not exist (what a shared-assets change does)
                f.write_text(REF.sub("assets/0123456789/", f.read_text()))
            self.assertTrue(missing_refs(pub))
            pages, _ = registry.load()
            res = service.rebuild_site({k: p for k, p in pages.items()}, pub)
            self.assertTrue(res["lab_repointed"]); self.assertEqual(missing_refs(pub), [])          # pages repointed before the old hash was pruned
            ver = assemble.public_asset_version(); self.assertTrue((pub / "assets" / ver / "theme.css").is_file())
            page = (pub / "lab/completed-fertility/2026-11-11/index.html").read_text()
            self.assertIn(f"assets/{ver}/theme.css", page)
            before = (pub / "lab/completed-fertility/2026-11-11/piece.js").read_bytes(); self.assertEqual(before, (ROOT / "public/lab/completed-fertility/2026-11-11/piece.js").read_bytes())   # content untouched
            self.assertEqual(service.rebuild_site(pages, pub)["lab_repointed"], [])               # idempotent


if __name__ == "__main__":
    unittest.main()
