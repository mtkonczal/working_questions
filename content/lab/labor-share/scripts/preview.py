"""Render the draft page the way `lab publish` would, into tmp/lab-preview/ (git-ignored), without touching public/.
Run from the repo root:  editor/.venv/bin/python content/lab/labor-share/scripts/preview.py
Then serve the repo root and open /tmp/lab-preview/public/lab/labor-share/index.html"""
import shutil, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from editor import lab, assemble  # noqa: E402

out = ROOT / "tmp" / "lab-preview" / "public"
piece = lab.load_piece("labor-share")
ver = assemble.copy_assets(out, shared=True)
dest = out / "lab" / "labor-share"
shutil.rmtree(dest, ignore_errors=True); (dest / "data").mkdir(parents=True)
(dest / "index.html").write_text(lab.render_page(piece, ver))
for name in ("piece.js", "piece.css"): shutil.copyfile(piece["src"] / name, dest / name)
for name in piece["files"] + ["PROVENANCE.md"]: shutil.copyfile(piece["src"] / "data" / name, dest / "data" / name)
print("preview:", dest / "index.html", "(status:", piece["status"] + ")")
