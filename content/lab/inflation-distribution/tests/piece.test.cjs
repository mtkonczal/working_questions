// Browser math (piece.js) vs R slice_reference. Regenerate fixtures with tests/piece-fixtures.R.
//   node content/lab/inflation-distribution/tests/prototype.test.cjs
const fs = require('fs'), path = require('path'), assert = require('assert');
const P = require('../piece.js');
const data = JSON.parse(fs.readFileSync(path.join(__dirname, '../data/distribution.json')));
const fx = JSON.parse(fs.readFileSync(path.join(__dirname, 'piece-fixtures.json')));
const near = (a, b, tol = 1e-9) => (a == null && !Number.isFinite(b)) || (Number.isNaN(b) && a == null) || Math.abs(a - b) <= tol;
let fails = 0;
for (const f of fx) {
  const m = data.measures[f.measure], pos = m.months.indexOf(f.month);
  const s = P.sliceStats(m, pos, f.window, {threshold: f.threshold, trim: f.trim, mode: 'spend'});
  const checks = {
    n_items: s.nItems === f.n_items, weight_month: s.weightMonth === f.weight_month && s.weightMonthRequested === f.weight_month_requested, covered: near(f.covered, s.covered), available: s.available === f.available,
    headline: near(f.headline, s.headline), weighted_mean: near(f.weighted_mean, s.weightedMean),
    weighted_median: near(f.weighted_median, s.weightedMedian), trimmed_mean: near(f.trimmed_mean, s.trimmedMean),
    n_above: s.nAbove === f.n_above, share_above: near(f.share_above, s.shareAbove),
    hist_count: JSON.stringify(s.hist.count) === JSON.stringify([].concat(f.hist_count)),
    hist_share: [].concat(f.hist_share).every((v, i) => near(v, s.hist.share[i]))
  };
  const bad = Object.keys(checks).filter(k => !checks[k]); fails += bad.length;
  console.log(`${bad.length ? 'FAIL' : 'ok  '} ${f.measure} ${f.month} ${f.window}m: n=${s.nItems} (R ${f.n_items}) covered=${s.covered.toFixed(4)} (R ${Number(f.covered).toFixed(4)}) available=${s.available} weights=${s.weightMonth}${s.weightFallback ? ' (requested ' + s.weightMonthRequested + ')' : ''}` +
    (s.available ? ` median=${s.weightedMedian.toFixed(6)} (R ${f.weighted_median.toFixed(6)}) trim=${s.trimmedMean.toFixed(6)} (R ${f.trimmed_mean.toFixed(6)}) above=${s.nAbove}/${(100 * s.shareAbove).toFixed(2)}% (R ${f.n_above}/${(100 * f.share_above).toFixed(2)}%)` : ` reason: ${P.reason(m, s, f.window)}`) +
    (bad.length ? ' MISMATCH: ' + bad.join(',') : ''));
}
// Gap rule and unavailable slice wording.
const m = data.measures.CPI, at = (mo, k) => P.sliceStats(m, m.months.indexOf(mo), k);
const a09 = at('2026-09', 12), a10 = at('2026-10', 12);
assert(a09.available && a09.weightFallback && a09.weightMonth === '2025-09' && a09.weightMonthRequested === '2025-10');
assert(/latest earlier month/.test(P.weightNote(a09)));
assert(!a10.available && a10.weightMonth === '2025-09' && /^Missing prices/.test(P.reason(m, a10, 12)));
assert(!at('2025-11', 1).available);
// Weighted bandwidth: equal weights reproduce the unweighted standard rule up to the quartile definition.
const xs = Array.from({length: 200}, (_, i) => Math.sin(i) * 0.05 + i * 0.0003), ws = xs.map(() => 1 / xs.length);
const ratio = P.bandwidthWeighted(xs.slice().sort((a, b) => a - b), ws) / P.bandwidth(xs.slice().sort((a, b) => a - b));
assert(ratio > 0.97 && ratio < 1.03, 'equal-weight bandwidth ratio ' + ratio);
console.log('equal-weight bandwidth ratio (weighted / unweighted): ' + ratio.toFixed(4));
assert.strictEqual(fails, 0, fails + ' mismatches');
console.log(`page math matches R slice_reference on ${fx.length} slices`);
