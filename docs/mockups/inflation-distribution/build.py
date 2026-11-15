"""Build a standalone review prototype, using the existing math and frozen artifact."""
from pathlib import Path
import base64
ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
OUT = ROOT / 'tmp/inflation-mockups'
OUT.mkdir(parents=True, exist_ok=True)
math = (ROOT/'content/lab/inflation-distribution/piece.js').read_text().split("if (typeof document !== 'undefined')")[0]
fonts = ''
for name, family, weight in [('bodoni-moda-500','Bodoni Moda',500),('bodoni-moda-700','Bodoni Moda',700),('jost-400','Jost',400),('jost-600','Jost',600),('libre-caslon-text-400','Libre Caslon Text',400)]:
    raw = base64.b64encode((ROOT/f'public/site/fonts/{name}.ttf').read_bytes()).decode()
    fonts += f"@font-face{{font-family:'{family}';font-weight:{weight};src:url(data:font/ttf;base64,{raw})}}"
html = (HERE/'shell.html').read_text().replace('/* FONTS */', fonts).replace('/* STYLES */',(HERE/'style.css').read_text())
html = html.replace('/* MATH */', math).replace('/* DATA */', 'const DATA='+ (ROOT/'public/lab/inflation-distribution/data/distribution.json').read_text()+';const META='+(ROOT/'public/lab/inflation-distribution/data/metadata.json').read_text()+';')
html = html.replace('/* APP */', (HERE/'app.js').read_text()).replace('/* D3 */',(ROOT/'public/site/vendor/d3-7.9.0.min.js').read_text())
(OUT/'index.html').write_text(html)
print(OUT/'index.html')

(OUT/'hybrids.html').write_text(html.replace('Six design studies', 'Chart Desk typography studies').replace('Design studies</span>', 'Chart Desk studies</span>'))

(OUT/'selected.html').write_text(html.replace('Six design studies', 'Chart Desk').replace('Design studies</span>', 'Chart Desk preview</span>'))
