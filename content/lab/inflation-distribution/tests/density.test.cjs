// The page's weighted Gaussian density against R stats::density. Usage: node density.test.cjs FIXTURES.json
const assert = require('node:assert/strict');
const fs = require('node:fs'), math = require('../piece.js');
const fixtures = JSON.parse(fs.readFileSync(process.argv[2]));
let worst = 0;
for (const f of fixtures.cases) {
  const d = math.density(f.values, f.weights, -0.10, 0.20, f.mode === 'spend');
  assert.ok(Math.abs(d.bw - f.bw) < 1e-12, `${f.name} ${f.mode}: bandwidth ${d.bw} != ${f.bw}`);
  for (let i = 0; i < 512; i++) {
    assert.ok(Math.abs(d.x[i] - f.x[i]) < 1e-11, `${f.name}: x grid`);
    const error = Math.abs(d.y[i] - f.y[i]); worst = Math.max(worst, error);
    assert.ok(error < 1e-8 * Math.max(1, Math.abs(f.y[i])), `${f.name} ${f.mode} y[${i}]: ${d.y[i]} != ${f.y[i]}`);
  }
}
console.log(`${fixtures.cases.length} R fixture cases passed; worst absolute density error ${worst}; R ${fixtures.r_version}`);
