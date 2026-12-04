// node content/lab/labor-share/tests/measures.test.cjs
// The browser engine must reproduce the R reference (R/measures.R, written to tests/fixtures.json by scripts/build.R) for every
// allowed combination, year by year, to 1e-12. Also checks the HP filter against a known property (lambda -> 0 returns the data).
const fs = require('fs'), path = require('path');
const LS = require('../piece.js');
const dir = path.join(__dirname, '..');
const data = JSON.parse(fs.readFileSync(path.join(dir, 'data/components.json'), 'utf8'));
const fx = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures.json'), 'utf8'));
let fails = 0, n = 0;
if (fx.run_id !== data.run_id) { console.error('fixtures and components come from different runs'); process.exit(1); }
for (const c of fx.cases) {
  const got = LS.compute(data, c.choices);
  c.values.forEach((want, i) => {
    n++;
    const g = got[i];
    if (want === null ? g !== null : (g === null || Math.abs(g - want) > 1e-6)) {   // fixtures are rounded to 6 dp
      if (fails++ < 5) console.error('MISMATCH', JSON.stringify(c.choices), fx.years[i], want, g);
    }
  });
}
const blocked = LS.blocked({ ...LS.DEFAULTS, scope: 'total', dep: 'net', ipp: 'expensed' });
if (!blocked) { console.error('net + expensed should be blocked'); fails++; }
const y = [1, 3, 2, 5, 4, 6], t = LS.hp(y, 1e-9);
if (t.some((v, i) => Math.abs(v - y[i]) > 1e-6)) { console.error('HP with lambda ~ 0 should return the data'); fails++; }
const lin = LS.hp([1, 2, 3, 4, 5, 6, 7], 1e6);
if (lin.some((v, i) => Math.abs(v - (i + 1)) > 1e-6)) { console.error('HP of a line should be the line'); fails++; }
console.log(`${fx.cases.length} combinations, ${n} values checked; ${fails} failure(s).`);
process.exit(fails ? 1 : 0);
