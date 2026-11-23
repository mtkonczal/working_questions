/* Make your own labor share. Part 1: the engine (mirrors R/measures.R; tests/measures.test.cjs checks every allowed combination against
   the R fixtures). Part 2: the page. Works as a browser global (window.LaborShare) and as a CommonJS module (node tests). */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.LaborShare = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const DEFAULTS = { scope: 'total', props: 'share', taxes: 'split', housing: 'in', govt: 'in', dep: 'gross', ipp: 'capitalized', income: 'gdp' };

  // Every choice, its options, and the plain-language text the interfaces use. `who` names who argues for it.
  const CHOICES = [
    { id: 'scope', q: 'Whose income are we splitting?', options: [
      { v: 'total', label: 'The whole economy', who: 'Karabarbounis preferred' },
      { v: 'corporate', label: 'Corporations only', who: 'Karabarbounis preferred' },
      { v: 'nonfin', label: 'Nonfinancial corporations only', who: 'Common in macro work' }] },
    { id: 'props', q: 'A plumber owns her van. How much of her income is pay?', totalOnly: true, options: [
      { v: 'share', label: 'Same split as everyone else', who: 'Karabarbounis preferred' },
      { v: 'wage', label: 'She earns what employees earn', who: 'BLS method' },
      { v: 'capital', label: 'None of it: it is all profit', who: 'Lower bound' },
      { v: 'half', label: 'Half of it', who: 'Rule of thumb' },
      { v: 'most', label: 'Three-quarters of it', who: 'Smith, Yagan, Zidar and Zwick (2019)' },
      { v: 'labor', label: 'All of it: it is all pay', who: 'Upper bound' }] },
    { id: 'taxes', q: 'Sales and property taxes come off the top. Who pays?', options: [
      { v: 'split', label: 'Split them like everything else', who: 'Karabarbounis' },
      { v: 'capital', label: 'Count them on capital’s side', who: 'Plain GDP denominator' }] },
    { id: 'housing', q: 'Homeowners rent their houses to themselves. Count it?', totalOnly: true, options: [
      { v: 'in', label: 'Yes, housing is capital income', who: 'Karabarbounis' },
      { v: 'out', label: 'No, take housing out', who: 'Rognlie (2015)' }] },
    { id: 'govt', q: 'Government makes no profit. Keep it in?', totalOnly: true, options: [
      { v: 'in', label: 'Keep government in', who: 'Karabarbounis' },
      { v: 'out', label: 'Private economy only', who: 'Production-function view' }] },
    { id: 'dep', q: 'Machines wear out. Is that income?', options: [
      { v: 'gross', label: 'Yes, count depreciation (gross)', who: 'Karabarbounis' },
      { v: 'net', label: 'No, take it out (net)', who: 'Piketty; Rognlie' }] },
    { id: 'ipp', q: 'Is software and R&D an investment or a cost?', totalOnly: true, options: [
      { v: 'capitalized', label: 'Investment (BEA since 1999)', who: 'BEA' },
      { v: 'expensed', label: 'A cost (pre-1999 rules)', who: 'Koh, Santaeulàlia-Llopis and Zheng (2020)' }] },
    { id: 'income', q: 'Measure the economy by what it buys or what it earns?', totalOnly: true, options: [
      { v: 'gdp', label: 'Spending (GDP)', who: 'Karabarbounis' },
      { v: 'gdi', label: 'Incomes (GDI)', who: 'Income-side purists' }] }
  ];

  function blocked(ch) {
    if (ch.scope === 'total' && ch.dep === 'net' && ch.ipp === 'expensed')
      return 'Net of depreciation with R&D expensed needs depreciation on intellectual property alone, which the NIPA flat files do not carry.';
    return null;
  }

  // Which choices are live for this scope (corporate scopes ignore the total-economy-only ones).
  function active(ch) { return CHOICES.filter(c => !(c.totalOnly && ch.scope !== 'total')).map(c => c.id); }

  function compute(data, choices) {
    const ch = Object.assign({}, DEFAULTS, choices || {});
    const why = blocked(ch); if (why) throw new Error(why);
    const S = data.series, n = data.years.length, out = new Array(n);
    const g = k => S[k];
    for (let i = 0; i < n; i++) {
      const v = k => { const x = g(k)[i]; return x === null || x === undefined ? NaN : x; };
      let r;
      if (ch.scope === 'corporate' || ch.scope === 'nonfin') {
        const p = ch.scope === 'corporate' ? 'c_' : 'nfc_';
        let Y = v(p + 'gva'); const CE = v(p + 'comp'), Tx = v(p + 'tax'), CFC = v(p + 'cfc');
        if (ch.dep === 'net') Y -= CFC;
        const D = ch.taxes === 'split' ? Y - Tx : Y;
        r = CE / D;
      } else {
        let Y = ch.income === 'gdp' ? v('gdp') : v('gdi');
        let CE = v('comp'), Tx = v('tax') - v('sub'), PI = v('prop'), CFC = v('cfc');
        let WS = v('ws_nonag') + v('ws_ag'); const SE = v('se_nonag') + v('se_ag');
        if (ch.housing === 'out') { Y -= v('h_gva'); CE -= v('h_comp'); Tx -= v('h_tax') - v('h_sub'); PI -= v('h_prop'); CFC -= v('h_cfc'); }
        if (ch.govt === 'out') { Y -= v('g_gva'); CE -= v('g_comp'); CFC -= v('g_gva') - v('g_comp'); WS -= v('ws_gov'); }
        if (ch.ipp === 'expensed') Y -= v('ipp_priv');
        if (ch.dep === 'net') Y -= CFC;
        const D = ch.taxes === 'split' ? Y - Tx : Y;
        r = ch.props === 'share' ? CE / (D - PI) : ch.props === 'wage' ? CE * (1 + SE / WS) / D : ch.props === 'capital' ? CE / D :
            ch.props === 'half' ? (CE + 0.5 * PI) / D : ch.props === 'most' ? (CE + 0.75 * PI) / D : (CE + PI) / D;
      }
      out[i] = Number.isFinite(r) ? r : null;
    }
    return out;
  }

  // --- trends: same three Karabarbounis reports (raw endpoints, linear, HP lambda = 100) ---------------------------------------
  function window_(years, vals, from, to) {
    const xs = [], ys = [];
    years.forEach((y, i) => { if (y >= from && y <= to && vals[i] !== null) { xs.push(y); ys.push(vals[i]); } });
    return { xs, ys };
  }
  function linear(xs, ys) {
    const n = xs.length, mx = xs.reduce((a, b) => a + b, 0) / n, my = ys.reduce((a, b) => a + b, 0) / n;
    let sxy = 0, sxx = 0; for (let i = 0; i < n; i++) { sxy += (xs[i] - mx) * (ys[i] - my); sxx += (xs[i] - mx) ** 2; }
    const b = sxy / sxx; return { slope: b, intercept: my - b * mx, fit: xs.map(x => my + b * (x - mx)) };
  }
  // Hodrick-Prescott trend: solve (I + lambda K'K) tau = y with a dense banded solve (n < 120, so plain Gaussian elimination is fine).
  function hp(ys, lambda) {
    const n = ys.length; if (n < 4) return ys.slice();
    const A = Array.from({ length: n }, () => new Float64Array(n));
    for (let i = 0; i < n; i++) A[i][i] = 1;
    for (let t = 0; t < n - 2; t++) { const idx = [t, t + 1, t + 2], w = [1, -2, 1];
      for (let a = 0; a < 3; a++) for (let b = 0; b < 3; b++) A[idx[a]][idx[b]] += lambda * w[a] * w[b]; }
    const y = Float64Array.from(ys);
    for (let c = 0; c < n; c++) { for (let r = c + 1; r < Math.min(n, c + 3); r++) { const f = A[r][c] / A[c][c]; if (!f) continue;
        for (let k = c; k < Math.min(n, c + 3); k++) A[r][k] -= f * A[c][k]; y[r] -= f * y[c]; } }
    const x = new Float64Array(n);
    for (let r = n - 1; r >= 0; r--) { let s = y[r]; for (let k = r + 1; k < Math.min(n, r + 3); k++) s -= A[r][k] * x[k]; x[r] = s / A[r][r]; }
    return Array.from(x);
  }
  // Change from `from` to `to`, in percentage points, by method: raw | linear | hp.
  function change(years, vals, from, to, method) {
    const { xs, ys } = window_(years, vals, from, to);
    if (xs.length < 2) return null;
    if (method === 'linear') { const l = linear(xs, ys); return (l.fit[l.fit.length - 1] - l.fit[0]) * 100; }
    if (method === 'hp') { const t = hp(ys, 100); return (t[t.length - 1] - t[0]) * 100; }
    return (ys[ys.length - 1] - ys[0]) * 100;
  }

  return { DEFAULTS, CHOICES, blocked, active, compute, change, hp, linear };
});

/* ================================================================================================================================
   Page: "Make your own labor share". Runs only on the Lab page (needs #ls-app); in node and on mockup pages only the engine above loads.
   Every number comes from the inlined data through the engine. Nothing is typed into the HTML.
   ================================================================================================================================ */
(function () {
  'use strict';
  if (typeof document === 'undefined' || !document.getElementById('ls-app')) return;
  const LS = window.LaborShare;
  const D = JSON.parse(document.getElementById('components-data').textContent);
  const META = JSON.parse(document.getElementById('metadata-data').textContent);
  const BLS = JSON.parse(document.getElementById('bls-data').textContent);
  const YEARS = D.years, FIRST = YEARS[0], LAST = YEARS[YEARS.length - 1], DEFAULT_FROM = 1980;
  const quarterIndex = (year, quarter) => year * 4 + quarter - 1;
  const quarterly = new Map(BLS.quarterly.map(([year, quarter, value]) => [quarterIndex(year, quarter), value / 100]));
  const annual = new Map(BLS.annual.map(([year, value]) => [year, value / 100]));
  const firstQuarter = quarterIndex(...BLS.quarterly[0]), lastQuarter = quarterIndex(...BLS.quarterly.at(-1));
  const periodBounds = mode => mode === 'bls' ? [Math.floor(firstQuarter / 4), Math.floor(lastQuarter / 4)] : [FIRST, LAST];
  const quarterLabel = index => `${Math.floor(index / 4)} Q${index % 4 + 1}`;
  const $ = id => document.getElementById(id);

  // ---- the case for and against every option (one sentence each; attributed where a paper makes the claim) --------------------
  const SHORT = { scope: 'Whose income', props: 'Self-employed income', taxes: 'Sales and property taxes', housing: 'Housing', govt: 'Government',
    dep: 'Depreciation', ipp: 'Software and R&D', income: 'Measure of the economy' };
  const ARGS = {
    scope: {
      total: ['Counts everyone who works, so it answers the distribution question directly.', 'Forces every choice below: the self-employed, housing, government.'],
      corporate: ['No self-employed income to split and no imputed rent; Karabarbounis’s other preferred measure.', 'Covers only half to three-fifths of GDP, and that slice grew, so composition moves the line.'],
      nonfin: ['Drops banks, whose output is mostly margins and fees and hard to measure. A standard measure in macro work.', 'Smaller still, and it drops a sector where a lot of very high pay goes.'] },
    props: {
      share: ['Assumes the self-employed use labor like everyone else, so nobody has to guess their wage. Karabarbounis’s pick.', 'Proprietors drop out entirely, so the shrinking of family farms and shops cannot move the line.'],
      wage: ['The BLS method: credit each self-employed worker with the average employee’s pay.', 'Values 1948 farm hours at factory pay, which pushes the early level very high and makes the fall look steepest.'],
      capital: ['The old, simple convention: only paychecks count as labor.', 'A plumber’s income is mostly her work, not her van. It also makes the 1940s look low.'],
      half: ['Splits the difference. A common rule of thumb in quick estimates.', 'Arbitrary: the right split surely differs between a farm and a law partnership.'],
      most: ['Smith, Yagan, Zidar and Zwick (2019) find about three-quarters of top pass-through profit is a return to the owner’s own skill.', 'Their estimate is for top earners in recent tax data, not 1948 farmers.'],
      labor: ['Treats self-employment as work, which most of it is.', 'Ignores the van, the farm and the shop entirely. An upper bound.'] },
    taxes: {
      split: ['Sales and property taxes go to neither workers nor owners, so leave them out of the pie.', 'Someone ends up bearing the tax; splitting it evenly is a convenient guess.'],
      capital: ['Simplest: labor’s share of everything produced.', 'A sales-tax hike would show up as a fall in labor’s share.'] },
    housing: {
      in: ['A house is capital earning a return; owning a home is owning capital. Karabarbounis keeps it.', 'Most of it is rent homeowners pay themselves, imputed and measured with error.'],
      out: ['Rognlie (2015) finds housing drives most of the long rise in the net capital share. Take it out to see business.', 'Rising home values are part of how capital’s slice really grew.'] },
    govt: {
      in: ['Government is the largest employer; its payroll is part of how income is divided.', 'By convention government books no profit, so its labor share is set by accounting rules.'],
      out: ['To study business decisions and technology, look only at the private sector.', 'Government’s size swung hugely in the 1940s, so taking it out reshapes the early years.'] },
    dep: {
      gross: ['Worn-out machines use real resources, and firms decide on gross output. Karabarbounis prefers gross.', 'Fast-wearing computers and software inflate capital’s gross slice without making owners richer.'],
      net: ['Nobody can spend depreciation; net income is what is actually divided (Rognlie 2015; Bridgman 2018).', 'Depreciation is estimated, not observed, so the net share carries more measurement error.'] },
    ipp: {
      capitalized: ['Software and R&D are used for years, like machines. BEA has counted them as investment since 1999 and 2013.', 'Much of it is employees’ own work; capitalizing it turns a labor cost into capital income.'],
      expensed: ['Koh, Santaeulàlia-Llopis and Zheng (2020) attribute much of the long-run decline to capitalizing intellectual property.', 'Treating software like paper clips hides capital the economy really built.'] },
    income: {
      gdp: ['The standard denominator, measured from spending.', 'The wages on top come from the income side, so the statistical discrepancy creeps in.'],
      gdi: ['Numerator and denominator from the same income accounts.', 'In practice it barely matters here: the two differ only by the statistical discrepancy.'] }
  };
  // ---- computation ---------------------------------------------------------------------------------------------------------
  const norm = ch => { const c = Object.assign({}, LS.DEFAULTS, ch); if (c.scope !== 'total') LS.CHOICES.forEach(x => { if (x.totalOnly) c[x.id] = LS.DEFAULTS[x.id]; }); return c; };
  const key = c => LS.CHOICES.map(x => c[x.id]).join('|');
  const memo = new Map();
  function series(ch) { const c = norm(ch), k = key(c); if (LS.blocked(c)) return null; if (!memo.has(k)) memo.set(k, LS.compute(D, c)); return memo.get(k); }
  const ALL = (() => { const out = [], seen = new Set();
    (function rec(i, ch) { if (i === LS.CHOICES.length) { const c = norm(ch), k = key(c); if (!seen.has(k) && !LS.blocked(c)) { seen.add(k); out.push(c); } return; }
      LS.CHOICES[i].options.forEach(o => rec(i + 1, Object.assign({}, ch, { [LS.CHOICES[i].id]: o.v }))); })(0, {});
    return out; })();
  const at = (v, y) => v[y - FIRST];
  function result(ch, { from, to }) {
    const vals = series(ch);
    if (!vals) return null;
    let y0 = from, y1 = to;
    while (y0 <= to && at(vals, y0) === null) y0++;
    while (y1 >= y0 && at(vals, y1) === null) y1--;
    const start = y0 <= y1 ? at(vals, y0) : null, end = y0 <= y1 ? at(vals, y1) : null;
    return { vals, y0, y1, start, end, pp: y0 < y1 ? (end - start) * 100 : null };
  }
  const ENV = YEARS.map((y, i) => { let lo = Infinity, hi = -Infinity; ALL.forEach(c => { const v = series(c)[i]; if (v !== null) { lo = Math.min(lo, v); hi = Math.max(hi, v); } }); return [lo, hi]; });

  // ---- formatting ----------------------------------------------------------------------------------------------------------
  const pct = x => (x * 100).toFixed(1) + '%';
  const pts = x => Math.abs(x).toFixed(1);
  const signed = x => (x > 0.05 ? '+' : x < -0.05 ? '−' : '±') + Math.abs(x).toFixed(1);
  const effShort = d => d === null ? 'not available' : Math.abs(d) < 0.05 ? 'no change' : `${d < 0 ? '−' : '+'}${pts(d)} pts`;
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  // ---- state in the URL hash -----------------------------------------------------------------------------------------------
  function readHash() {
    const p = new URLSearchParams(location.hash.slice(1)), ch = {};
    LS.CHOICES.forEach(c => { const v = p.get(c.id); if (v && c.options.some(o => o.v === v)) ch[c.id] = v; });
    const f = +p.get('from'), t = +p.get('to'), choices = { ...LS.DEFAULTS, ...ch };
    const requested = p.get('series'), mode = ['bls', 'both'].includes(requested) ? requested : 'own';
    const [first, last] = periodBounds(mode), gap = mode === 'bls' ? 0 : 1;
    const to = Number.isInteger(t) && t >= first + gap && t <= last ? t : last;
    const from = Number.isInteger(f) && f >= first && f <= to - gap ? f : Math.min(DEFAULT_FROM, to - gap);
    return { choices: LS.blocked(norm(choices)) ? { ...LS.DEFAULTS } : choices, from, to, mode };
  }
  function writeHash() {
    const p = new URLSearchParams();
    LS.CHOICES.forEach(c => { if (S.choices[c.id] !== LS.DEFAULTS[c.id]) p.set(c.id, S.choices[c.id]); });
    if (S.from !== DEFAULT_FROM) p.set('from', S.from);
    if (S.to !== periodBounds(S.mode)[1]) p.set('to', S.to);
    if (S.mode !== 'own') p.set('series', S.mode);
    history.replaceState(null, '', p.toString() ? '#' + p : location.pathname + location.search);
  }
  let S = readHash();
  let previous = null;

  function drawChart(r, compare) {
    const container = $('chart'), w = container.clientWidth, h = w < 600 ? 240 : 300;
    const m = { t: 15, r: 61, b: 30, l: 35 };
    const { mode } = S, blsOnly = mode === 'bls', both = mode === 'both';
    const from = blsOnly ? quarterIndex(S.from, 1) : S.from;
    const to = blsOnly ? Math.min(quarterIndex(S.to, 4), lastQuarter) : S.to;
    const periods = Array.from({ length: to - from + 1 }, (_, i) => from + i);
    const primary = blsOnly ? p => quarterly.get(p) ?? null : y => at(r.vals, y);
    const secondary = both ? y => annual.get(y) ?? null : null;
    const extent = compare ? periods.flatMap(y => at(ENV, y)) : periods.map(primary).filter(v => v !== null);
    if (secondary) extent.push(...periods.map(secondary).filter(v => v !== null));
    const min = (extent.length ? Math.min(...extent) * 100 : 0) - 0.5;
    const max = (extent.length ? Math.max(...extent) * 100 : 3) + 0.5;
    const step = [1, 2, 5, 10, 20, 25, 50].find(n => n >= (max - min) / 5);
    const lo = Math.floor(min / step) * step, hi = Math.ceil(max / step) * step;
    const right = w - m.r, bottom = h - m.b;
    const X = y => m.l + (y - from) / (to - from || 1) * (right - m.l);
    const Y = v => m.t + (hi - v * 100) / (hi - lo) * (bottom - m.t);
    const last = periods.findLast(p => primary(p) !== null);
    const lastBls = secondary ? periods.findLast(p => secondary(p) !== null) : undefined;
    const periodLabel = blsOnly ? quarterLabel : String;
    const summary = last === undefined ? 'Your measure has no observations in the selected years.'
      : `${blsOnly ? 'BLS nonfarm business labor share' : 'Your labor share'} in ${periodLabel(last)} was ${pct(primary(last))}.`;
    const title = both ? 'Annual labor share, your measure and BLS nonfarm business.' : blsOnly ? 'Quarterly labor share.' : 'Annual labor share.';
    const blsSummary = lastBls === undefined ? '' : ` BLS labor share in ${lastBls} was ${pct(secondary(lastBls))}.`;
    let svg = `<svg viewBox="0 0 ${w} ${h}" role="img" tabindex="0" aria-label="${title} ${summary}${blsSummary}" aria-describedby="chart-instructions">`;
    for (let tick = lo; tick <= hi; tick += step) {
      const y = Y(tick / 100);
      svg += `<line class="g" x1="${m.l}" x2="${right}" y1="${y}" y2="${y}"/><text class="t" x="${m.l - 6}" y="${y + 4}" text-anchor="end">${tick}%</text>`;
    }
    const labelGap = Math.max(38, (right - m.l) / 10);
    const yearStep = [1, 2, 5, 10, 20, 50].find(n => n * (right - m.l) / (S.to - S.from || 1) >= labelGap) || 50;
    const tickLabel = blsOnly && S.to - S.from <= 2 ? quarterLabel : p => String(blsOnly ? Math.floor(p / 4) : p);
    let lastLabel = X(from);
    periods.forEach(y => {
      const x = X(y);
      const interval = blsOnly && S.to - S.from <= 2 ? 1 : yearStep * (blsOnly ? 4 : 1);
      const gap = blsOnly && S.to - S.from <= 2 ? 56 : 38;
      if (y !== from && y !== to && (y % interval !== 0 || x - lastLabel < gap || right - x < gap || tickLabel(y) === tickLabel(to))) return;
      svg += `<text class="t" x="${x}" y="${h - 10}" text-anchor="middle">${tickLabel(y)}</text>`;
      lastLabel = x;
    });
    const path = getValue => {
      let d = '', pen = false;
      for (const period of periods) {
        const value = getValue(period);
        if (value === null) { pen = false; continue; }
        d += (pen ? 'L' : 'M') + X(period).toFixed(1) + ' ' + Y(value).toFixed(1);
        pen = true;
      }
      return d;
    };
    svg += `<line class="axis" x1="${m.l}" x2="${right}" y1="${bottom}" y2="${bottom}"/>`;
    if (compare) ALL.forEach(c => {
      const vals = series(c);
      if (vals === r.vals) return;
      const line = path(y => at(vals, y));
      if (line) svg += `<path class="alternative" d="${line}"/>`;
    });
    const endpoints = [];
    function drawSeries(getValue, end, bls) {
      if (end === undefined) return;
      const value = getValue(end), x = X(end), y = Y(value);
      svg += `<path class="${bls ? 'bls' : 'you'}" d="${path(getValue)}"/><circle class="${bls ? 'bls-dot' : 'dot'}" cx="${x}" cy="${y}" r="4"/>`;
      endpoints.push({ value, x, y, labelY: y, bls });
    }
    drawSeries(secondary, lastBls, true);
    drawSeries(primary, last, blsOnly);
    endpoints.sort((a, b) => a.y - b.y);
    const [upper, lower] = endpoints, gap = 23;
    if (lower && Math.abs(upper.x - lower.x) < 50 && lower.y - upper.y < gap) {
      const middle = Math.max(m.t + gap / 2, Math.min(bottom - gap / 2, (upper.y + lower.y) / 2));
      upper.labelY = middle - gap / 2;
      lower.labelY = middle + gap / 2;
    }
    for (const { value, x, y, labelY, bls } of endpoints) {
      const type = bls ? 'endpoint-bls' : 'endpoint-own';
      if (labelY !== y) svg += `<line class="endpoint-leader ${type}" x1="${x + 4}" y1="${y}" x2="${x + 10}" y2="${labelY}"/>`;
      svg += `<text class="dl ${type}" x="${x + 12}" y="${labelY + 5}">${pct(value)}</text>`;
    }
    svg += `<g class="inspect" visibility="hidden" aria-hidden="true"><line class="year-guide" y1="${m.t}" y2="${bottom}"/><circle class="${blsOnly ? 'bls-dot' : 'dot'}" r="4"/><circle class="bls-dot" r="4"/></g></svg>`;
    container.innerHTML = svg;
    bindYearTooltip(container.firstElementChild, { primary, secondary, last, periodLabel },
      { w, h, X, Y, from, to, left: m.l, right, top: m.t, bottom });
  }

  function bindYearTooltip(svg, data, plot) {
    const tip = $('year-tooltip'), readable = $('year-value');
    const guide = svg.querySelector('.inspect'), line = guide.querySelector('line'), dots = guide.querySelectorAll('circle');
    let year = data.last ?? plot.to;
    function hide() {
      tip.hidden = true;
      guide.setAttribute('visibility', 'hidden');
      readable.textContent = '';
    }
    function show(value, announce = false) {
      year = Math.min(plot.to, Math.max(plot.from, value));
      const share = data.primary(year), blsShare = data.secondary?.(year) ?? null;
      const anchor = share ?? blsShare;
      const x = plot.X(year), y = anchor === null ? plot.top + 20 : plot.Y(anchor);
      line.setAttribute('x1', x);
      line.setAttribute('x2', x);
      [share, blsShare].forEach((value, i) => {
        dots[i].style.display = value === null ? 'none' : '';
        dots[i].setAttribute('cx', x);
        dots[i].setAttribute('cy', value === null ? 0 : plot.Y(value));
      });
      guide.setAttribute('visibility', 'visible');
      const format = v => v === null ? 'No observation' : pct(v);
      const valueText = data.secondary ? `Your measure: ${format(share)} · BLS: ${format(blsShare)}` : format(share);
      const label = data.periodLabel(year);
      tip.textContent = `${label} · ${valueText}`;
      tip.hidden = false;
      const tipLeft = x > plot.w / 2 ? x - tip.offsetWidth - 10 : x + 10;
      tip.style.left = Math.max(0, Math.min(plot.w - tip.offsetWidth, tipLeft)) + 'px';
      tip.style.top = Math.min(plot.h - tip.offsetHeight, Math.max(0, y - tip.offsetHeight - 7)) + 'px';
      if (announce) readable.textContent = `${label}, ${valueText}`;
    }
    function inspectPointer(event) {
      const rect = svg.getBoundingClientRect();
      const x = (event.clientX - rect.left) * plot.w / rect.width;
      const y = (event.clientY - rect.top) * plot.h / rect.height;
      if (x < plot.left || x > plot.right || y < plot.top || y > plot.bottom) return hide();
      show(Math.round(plot.from + (x - plot.left) / (plot.right - plot.left) * (plot.to - plot.from)));
    }
    hide();
    svg.addEventListener('pointermove', e => { if (e.pointerType !== 'touch') inspectPointer(e); });
    svg.addEventListener('pointerleave', e => { if (e.pointerType !== 'touch') hide(); });
    svg.addEventListener('click', inspectPointer);
    svg.addEventListener('focus', () => show(year, true));
    svg.addEventListener('blur', hide);
    svg.addEventListener('keydown', event => {
      const next = { ArrowLeft: year - 1, ArrowRight: year + 1, Home: plot.from, End: plot.to }[event.key];
      if (event.key === 'Escape') hide();
      else if (next !== undefined) { event.preventDefault(); show(next, true); }
    });
  }

  function distribution(benchmark) {
    const measures = ALL.map(c => result(c, S)).filter(r => r.pp !== null);
    const step = 2, values = measures.map(r => r.pp);
    const extent = benchmark === null ? values : [...values, benchmark];
    const lo = Math.min(0, Math.floor(Math.min(...extent) / step) * step);
    const hi = Math.max(step, (Math.floor(Math.max(...extent) / step) + 1) * step);
    const bins = Array.from({ length: (hi - lo) / step }, () => 0);
    values.forEach(value => { bins[Math.floor(value / step) - lo / step]++; });
    return { lo, hi, step, bins, count: measures.length, laterStarts: measures.some(r => r.y0 !== S.from) };
  }

  function histogram(r, d, prior, benchmark) {
    const w = $('histogram').clientWidth, left = 39, right = w - 18, top = 14, bottom = 116;
    const X = v => left + (v - d.lo) / (d.hi - d.lo) * (right - left);
    const maxCount = Math.ceil(Math.max(...d.bins) / 10) * 10;
    const Y = n => bottom - n / maxCount * (bottom - top);
    const startLabel = prior ? ` Previously ${signed(prior.pp)} points.` : '';
    const yourChange = r.pp === null ? 'Your measure has no change estimate for these years.' : `Your measure is ${signed(r.pp)} points.`;
    const benchmarkLabel = benchmark === null ? '' : ` BLS nonfarm business: ${signed(benchmark)} points.`;
    let s = `<svg viewBox="0 0 ${w} 146" role="img" aria-label="Number of measures by change in labor share, in percentage points. ${yourChange}${startLabel}${benchmarkLabel}">`;
    [0, maxCount / 2, maxCount].forEach(n => {
      s += `<line class="g" x1="${left}" x2="${right}" y1="${Y(n)}" y2="${Y(n)}"/><text class="t" x="${left - 7}" y="${Y(n) + 4}" text-anchor="end">${n}</text>`;
    });
    const barWidth = X(d.lo + d.step) - left;
    d.bins.forEach((count, i) => {
      if (!count) return;
      const start = d.lo + i * d.step;
      s += `<rect class="bin" x="${X(start) + 0.75}" y="${Y(count)}" width="${barWidth - 1.5}" height="${bottom - Y(count)}"><title>${start} to ${start + d.step} points: ${count} measures</title></rect>`;
    });
    s += `<line class="zero" x1="${X(0)}" x2="${X(0)}" y1="${top}" y2="${bottom}"/><line class="axis" x1="${left}" x2="${right}" y1="${bottom}" y2="${bottom}"/>`;
    for (let tick = d.lo; tick <= d.hi; tick += d.step) {
      if (tick !== 0 && (tick < 0 ? -tick : tick) * barWidth / d.step < 29) continue;
      if (tick !== 0 && tick % (d.step * Math.ceil(34 / barWidth)) !== 0) continue;
      const label = tick < 0 ? `−${-tick}` : tick > 0 ? `+${tick}` : '0';
      s += `<text class="t" x="${X(tick)}" y="137" text-anchor="middle">${label}</text>`;
    }
    if (prior) s += `<line class="prior" x1="${X(prior.pp)}" x2="${X(prior.pp)}" y1="${top + 5}" y2="${bottom}"/>`;
    if (r.pp !== null) s += `<line class="current" x1="${X(r.pp)}" x2="${X(r.pp)}" y1="${top + 5}" y2="${bottom}"/><circle class="dot" cx="${X(r.pp)}" cy="${top + 5}" r="4"/>`;
    if (benchmark !== null) s += `<line class="bls" x1="${X(benchmark)}" x2="${X(benchmark)}" y1="${top + 5}" y2="${bottom}"/><circle class="bls-dot" cx="${X(benchmark)}" cy="${top + 5}" r="4"/>`;
    return s + '</svg>';
  }

  // ---- page --------------------------------------------------------------------------------------------------------------
  function changeSelection(next, decision) {
    const before = S.mode === 'bls' ? null : result(S.choices, S);
    previous = before && next.from === S.from && next.to === S.to && before.pp !== null && series(next.choices) !== before.vals
      ? { ...before, decision } : null;
    S = next;
    render();
  }

  function set(id, v) {
    const next = { ...S, choices: { ...S.choices, [id]: v } };
    if (S.choices[id] === v || LS.blocked(norm(next.choices))) return;
    changeSelection(next, SHORT[id]);
  }

  function setPeriod(from, to) {
    const [first, last] = periodBounds(S.mode), gap = S.mode === 'bls' ? 0 : 1;
    if (!Number.isInteger(from) || !Number.isInteger(to) || from < first || to > last || to - from < gap ||
        (from === S.from && to === S.to)) return;
    changeSelection({ ...S, from, to });
  }

  function setMode(mode) {
    const [oldFirst, oldLast] = periodBounds(S.mode), [first, last] = periodBounds(mode);
    const to = S.to === oldLast ? last : Math.min(S.to, last);
    const from = S.from === oldFirst && S.to === oldLast ? first : Math.max(first, S.from);
    const gap = mode === 'bls' ? 0 : 1;
    const end = Math.max(first + gap, to);
    changeSelection({ ...S, mode, from: Math.min(from, end - gap), to: end });
  }

  function drawPlots() {
    const blsOnly = S.mode === 'bls', both = S.mode === 'both';
    const r = blsOnly ? null : result(S.choices, S), compare = !blsOnly && $('compare').checked;
    $('comparison').hidden = !compare;
    $('line-key').hidden = !compare && !both;
    $('line-key').querySelector('.k-bls').hidden = !both;
    $('line-key').querySelector('.k-all').hidden = !compare;
    drawChart(r, compare);
    if (!compare) {
      $('histogram').replaceChildren();
      $('movement').textContent = '';
      return;
    }
    const benchmark = both && annual.has(S.from) && annual.has(S.to)
      ? (annual.get(S.to) - annual.get(S.from)) * 100 : null;
    const d = distribution(benchmark);
    $('distribution-period').textContent = `${d.count} measures by change in percentage points, ${S.from}–${S.to}.`;
    $('coverage').hidden = !d.laterStarts && d.count === ALL.length;
    $('coverage').textContent = d.count < ALL.length
      ? 'Measures need at least two annual observations in the selected period. Employee-wage estimates for the self-employed begin in 1948.'
      : 'Employee-wage estimates for the self-employed use 1948 as their first observation.';
    $('histogram').innerHTML = histogram(r, d, previous, benchmark);
    const before = previous ? `<span><i class="marker prior-key"></i>Previous: ${signed(previous.pp)} pp</span>` : '';
    const movement = previous && r.pp !== null ? `<span>${previous.decision}: ${effShort(r.pp - previous.pp)}</span>` : '';
    const current = r.pp === null ? 'Your measure needs two observations for a change estimate.'
      : `<span><i class="marker"></i>Your measure: ${signed(r.pp)} pp</span>`;
    const bls = benchmark === null ? '' : `<span><i class="marker k-bls"></i>BLS: ${signed(benchmark)} pp</span>`;
    $('movement').innerHTML = current + before + movement + bls;
  }

  function drawPeriod() {
    const [first, last] = periodBounds(S.mode), gap = S.mode === 'bls' ? 0 : 1;
    for (const id of ['from', 'to']) {
      const select = $(id), span = `${first}-${last}`;
      if (select.dataset.span === span) continue;
      select.innerHTML = Array.from({ length: last - first + 1 }, (_, i) => `<option value="${first + i}">${first + i}</option>`).join('');
      select.dataset.span = span;
    }
    $('from').value = S.from;
    $('to').value = S.to;
    for (const option of $('from').options) option.disabled = Number(option.value) > S.to - gap;
    for (const option of $('to').options) option.disabled = Number(option.value) < S.from + gap;
    $('since-1980').setAttribute('aria-pressed', S.from === DEFAULT_FROM && S.to === last);
    $('all-time').setAttribute('aria-pressed', S.from === first && S.to === last);
  }

  function render() {
    const blsOnly = S.mode === 'bls', both = S.mode === 'both';
    $('series').value = S.mode;
    $('compare-control').hidden = document.querySelector('.switchboard').hidden = blsOnly;
    $('chart-title').textContent = blsOnly ? 'Nonfarm business labor share, quarterly'
      : both ? 'Labor share, annual measures' : 'Labor’s share of income';
    $('chart-instructions').textContent = `Use the left and right arrow keys to inspect ${blsOnly ? 'quarterly' : 'annual'} values.`;
    $('chart-source').textContent = blsOnly ? `BLS Productivity and Costs, ${BLS.release}. Mike Konczal.`
      : both ? `BEA national accounts and BLS Productivity and Costs, ${BLS.release}. Mike Konczal.`
      : 'BEA national accounts and BLS household survey. Mike Konczal.';
    drawPeriod();
    drawPlots();
    writeHash();
    if (blsOnly) {
      const last = Math.min(quarterIndex(S.to, 4), lastQuarter);
      $('result').innerHTML = `Workers received <strong>${pct(quarterly.get(last))}</strong> of nonfarm business output in ${quarterLabel(last)}.`;
      return;
    }
    const r = result(S.choices, S);
    const change = r.pp === null ? '.' : Math.abs(r.pp) < 0.05 ? `, essentially unchanged from ${r.y0}.`
      : `, ${r.pp < 0 ? 'down' : 'up'} <strong>${pts(r.pp)} points</strong> from ${pct(r.start)} in ${r.y0}.`;
    $('result').innerHTML = r.end === null ? 'This measure has no observations in the selected years.'
      : `Workers got <strong>${pct(r.end)}</strong> of income in ${r.y1}${change}`;
    const active = LS.active(norm(S.choices));
    $('choices').innerHTML = LS.CHOICES.map(({ id, options }) => {
      if (!active.includes(id)) return `<fieldset class="choice inactive"><legend>${SHORT[id]}</legend><p class="arg">Applies to the whole economy only.</p></fieldset>`;
      const cur = S.choices[id], a = ARGS[id][cur];
      let blocked = false;
      const buttons = options.map(o => {
        const selected = o.v === cur, alternative = result({ ...S.choices, [id]: o.v }, S);
        blocked ||= alternative === null;
        const effect = alternative?.pp == null || r.pp === null ? null : alternative.pp - r.pp;
        return `<label class="option"><input type="radio" name="${id}" id="c-${id}-${o.v}" value="${o.v}"${selected ? ' checked' : ''}${alternative === null ? ' disabled' : ''}><span class="option-body"><span>${esc(o.label)}</span><span class="effect">${selected ? 'Selected' : effShort(effect)}</span></span></label>`;
      }).join('');
      const unavailable = blocked
        ? '<p class="arg">The published data cannot combine net income with expensing software and R&amp;D.</p>' : '';
      return `<fieldset class="choice"><legend>${SHORT[id]}</legend><div class="options">${buttons}</div>${unavailable}<div class="arguments" id="a-${id}"><p class="arg"><b>For</b> ${a[0]}</p><p class="arg"><b>Against</b> ${a[1]}</p></div></fieldset>`;
    }).join('');
  }
  $('choices').addEventListener('change', e => {
    const input = e.target;
    if (!input.matches('input[type="radio"]')) return;
    set(input.name, input.value);
    $(input.id).focus({ preventScroll: true });
  });
  $('compare').addEventListener('change', drawPlots);
  $('reset').addEventListener('click', () => changeSelection({ ...S, choices: { ...LS.DEFAULTS } }, 'Reset'));
  $('series').addEventListener('change', e => setMode(e.target.value));
  $('from').addEventListener('change', e => setPeriod(Number(e.target.value), S.to));
  $('to').addEventListener('change', e => setPeriod(S.from, Number(e.target.value)));
  $('since-1980').addEventListener('click', () => setPeriod(DEFAULT_FROM, periodBounds(S.mode)[1]));
  $('all-time').addEventListener('click', () => setPeriod(...periodBounds(S.mode)));

  $('vintage').textContent = `BEA national accounts (annual, through ${META.bea_last_year}) and BLS data, retrieved ${META.retrieved_utc.slice(0, 10)}; run ${META.run_id}.`;
  render();
  let rt; addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(drawPlots, 120); });
})();
