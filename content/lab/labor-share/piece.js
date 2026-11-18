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
  const YEARS = D.years, LAST = YEARS[YEARS.length - 1], STARTS = [1929, 1948, 1980, 2000], DEFAULT_FROM = 1948;
  const IDS = ['scope', 'props', 'taxes', 'housing', 'govt', 'dep', 'ipp', 'income', 'from'];
  const $ = id => document.getElementById(id);

  // ---- the case for and against every option (one sentence each; attributed where a paper makes the claim) --------------------
  const SHORT = { scope: 'Whose income', props: 'Self-employed income', taxes: 'Sales and property taxes', housing: 'Housing', govt: 'Government',
    dep: 'Depreciation', ipp: 'Software and R&D', income: 'Measure of the economy', from: 'Start year' };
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
      gdi: ['Numerator and denominator from the same income accounts.', 'In practice it barely matters here: the two differ only by the statistical discrepancy.'] },
    from: {
      1929: ['The start of the national accounts.', 'Depression and war make the 1930s and 1940s swing wildly. Solow (1958) doubted the share was ever constant.'],
      1948: ['Postwar, and where the CPS and quarterly accounts begin.', 'A few odd late-1940s readings can make the decline look like a round trip.'],
      1980: ['Before the long slide; where most decline stories start.', 'A high point for some measures, which exaggerates the fall.'],
      2000: ['Where nearly every measure turns down.', 'A short window that starts at the dot-com peak.'] }
  };
  const LINES = {
    intro: 'Capital Share is the name, and the other half of the national pie is my business. Folks argue about how big labor’s half really is. Let’s walk through every choice, the case for and against, and you decide.',
    scope: 'First, whose income are we dividing? The whole economy, or just the corporations?',
    props: 'Now, the plumber who owns her van. Part of what she earns is her work and part is the van. How much is labor?',
    taxes: 'Sales taxes and property taxes come off the top before anyone is paid. Where do they go?',
    housing: 'Every homeowner, the accountants say, pays rent to himself. Do we count that as capital’s income?',
    govt: 'Uncle Sam pays wages but earns no profit. Keep him in the picture?',
    dep: 'Machines wear out. Is the wear and tear somebody’s income?',
    ipp: 'Software and research: a machine that lasts, or an everyday expense?',
    income: 'Do we size the economy by what it spends or by what it earns?',
    from: 'Last one: where does the story start?'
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
  const at = (v, y) => v[YEARS.indexOf(y)];
  function result(ch, from) {
    const v = series(ch); if (!v) return null;
    let y0 = null; for (let i = 0; i < YEARS.length; i++) if (YEARS[i] >= from && v[i] !== null) { y0 = YEARS[i]; break; }
    return { vals: v, y0, start: at(v, y0), end: at(v, LAST), pp: (at(v, LAST) - at(v, y0)) * 100 };
  }
  const isActive = (ch, id) => id === 'from' || LS.active(norm(ch)).includes(id);
  function effects(S, id) {
    const base = result(S.choices, S.from).pp, out = {};
    if (id === 'from') { STARTS.forEach(f => { out[f] = result(S.choices, f).pp - base; }); return out; }
    LS.CHOICES.find(c => c.id === id).options.forEach(o => { const r = result(Object.assign({}, S.choices, { [id]: o.v }), S.from); out[o.v] = r ? r.pp - base : null; });
    return out;
  }
  const ENV = YEARS.map((y, i) => { let lo = Infinity, hi = -Infinity; ALL.forEach(c => { const v = series(c)[i]; if (v !== null) { lo = Math.min(lo, v); hi = Math.max(hi, v); } }); return [lo, hi]; });
  const options = id => id === 'from' ? STARTS.map(y => ({ v: y, label: String(y) })) : LS.CHOICES.find(c => c.id === id).options;
  const label = (id, v) => options(id).find(o => String(o.v) === String(v)).label;

  // ---- formatting ----------------------------------------------------------------------------------------------------------
  const pct = x => (x * 100).toFixed(1) + '%';
  const pts = x => Math.abs(x).toFixed(1);
  const signed = x => (x > 0.05 ? '+' : x < -0.05 ? '−' : '±') + Math.abs(x).toFixed(1);
  const effShort = d => d === null ? 'not available' : Math.abs(d) < 0.05 ? 'no change' : `${d < 0 ? '−' : '+'}${pts(d)} pts`;
  const effLong = d => d === null ? 'not available' : Math.abs(d) < 0.05 ? 'no change' : `${pts(d)} pts ${d < 0 ? 'steeper decline' : 'flatter decline'}`;
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  // ---- state in the URL hash -----------------------------------------------------------------------------------------------
  function readHash() {
    const p = new URLSearchParams(location.hash.slice(1)), ch = {};
    LS.CHOICES.forEach(c => { const v = p.get(c.id); if (v && c.options.some(o => o.v === v)) ch[c.id] = v; });
    const f = +p.get('from'), choices = Object.assign({}, LS.DEFAULTS, ch);
    return { choices: LS.blocked(norm(choices)) ? Object.assign({}, LS.DEFAULTS) : choices, from: STARTS.includes(f) ? f : DEFAULT_FROM };
  }
  function writeHash() {
    const p = new URLSearchParams();
    LS.CHOICES.forEach(c => { if (S.choices[c.id] !== LS.DEFAULTS[c.id]) p.set(c.id, S.choices[c.id]); });
    if (S.from !== DEFAULT_FROM) p.set('from', S.from);
    history.replaceState(null, '', p.toString() ? '#' + p : location.pathname + location.search);
  }
  let S = readHash();

  // ---- chart (SVG string; axis spans every measure from the start year, so moving the line is visible) -----------------------
  function chart(r) {
    // Drawn at the container's real width so the text stays legible on phones.
    const w = Math.max(320, Math.min(1000, Math.round($('chart').clientWidth || 1000))), h = w < 600 ? 240 : 300;
    const m = { t: 10, r: w < 600 ? 60 : 62, b: 32, l: 40 }, from = r.y0, idx = YEARS.indexOf(from);
    let lo = Infinity, hi = -Infinity; for (let i = idx; i < YEARS.length; i++) { lo = Math.min(lo, ENV[i][0]); hi = Math.max(hi, ENV[i][1]); }
    lo = Math.floor(lo * 20) / 20; hi = Math.ceil(hi * 20) / 20;
    const X = y => m.l + (y - from) / (LAST - from) * (w - m.l - m.r), Y = v => m.t + (hi - v) / (hi - lo) * (h - m.t - m.b);
    let s = `<svg viewBox="0 0 ${w} ${h}" role="img" aria-label="Labor share each year from ${from} to ${LAST} under your choices, ${pct(r.start)} to ${pct(r.end)}; shaded band shows the range of every measure">`;
    const step = w < 600 && hi - lo > 0.25 ? 0.1 : 0.05;
    for (let v = lo; v <= hi + 1e-9; v += step) s += `<line class="g" x1="${m.l}" x2="${w - m.r}" y1="${Y(v)}" y2="${Y(v)}"/><text class="t" x="${m.l - 8}" y="${Y(v) + 4}" text-anchor="end">${Math.round(v * 100)}%</text>`;
    const every = (LAST - from > 60 ? 20 : 10) * (w < 600 && LAST - from > 30 ? 2 : 1);
    YEARS.filter(y => y >= from).forEach(y => { if ((y % every === 0 && y - from >= every / 2) || y === from) s += `<text class="t" x="${X(y)}" y="${h - 10}" text-anchor="middle">${y}</text>`; });
    let up = '', dn = '';
    for (let i = idx; i < YEARS.length; i++) up += (up ? 'L' : 'M') + X(YEARS[i]).toFixed(1) + ' ' + Y(ENV[i][1]).toFixed(1);
    for (let i = YEARS.length - 1; i >= idx; i--) dn += 'L' + X(YEARS[i]).toFixed(1) + ' ' + Y(ENV[i][0]).toFixed(1);
    s += `<path class="band" d="${up}${dn}Z"/><line class="axis" x1="${m.l}" x2="${w - m.r}" y1="${h - m.b}" y2="${h - m.b}"/>`;
    let d = '', pen = false;
    for (let i = idx; i < YEARS.length; i++) { const v = r.vals[i]; if (v === null) { pen = false; continue; } d += (pen ? 'L' : 'M') + X(YEARS[i]).toFixed(1) + ' ' + Y(v).toFixed(1); pen = true; }
    s += `<path class="you" d="${d}"/><circle class="dot" cx="${X(LAST)}" cy="${Y(r.end)}" r="5"/><text class="dl" x="${X(LAST) + 9}" y="${Y(r.end) + 5}">${pct(r.end)}</text>`;
    return s + '</svg>';
  }

  // ---- Mr. Capital Share: an original mid-century cartoon guide (navy ink, white, gold). Not based on any trademarked mascot. --
  function capital(pose) {
    const ink = '#12365a', gold = '#e7aa28', W = `fill="#fff" stroke="${ink}" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"`;
    const arm = pose === 'present'
      ? `<path d="M150 196q30-6 44-30" fill="none" stroke="${ink}" stroke-width="22" stroke-linecap="round"/><path d="M188 168q4-16 18-18 10 0 8 8l-6 2q10-2 10 6t-10 6q6 4 0 10-8 6-24-2z" ${W}/>`
      : `<path d="M150 196q26-20 30-62" fill="none" stroke="${ink}" stroke-width="22" stroke-linecap="round"/><path d="M184 34L178 138" stroke="${ink}" stroke-width="5" stroke-linecap="round"/><circle cx="184" cy="32" r="5" fill="${gold}" stroke="${ink}" stroke-width="3"/><path d="M168 140q-4-16 10-20 8-2 12 4 6-2 8 4t-4 10q2 8-8 10-14 4-18-8z" ${W}/>`;
    return `<svg viewBox="0 0 230 250" aria-hidden="true">
      <path d="M40 250c0-50 26-74 72-74s74 24 74 74z" fill="${ink}"/><path d="M92 178l20 46 20-46z" fill="#fff" stroke="${ink}" stroke-width="3"/>
      <path d="M100 186l12 8 12-8-4 14h-16z" fill="${gold}" stroke="${ink}" stroke-width="3" stroke-linejoin="round"/><path d="M78 186l20 40M146 186l-20 40" stroke="#fff" stroke-width="3"/>
      <circle cx="72" cy="212" r="7" fill="#fff" stroke="${ink}" stroke-width="2.5"/>${arm}
      <path d="M100 160v20h24v-20" fill="#fff" stroke="${ink}" stroke-width="4"/><ellipse cx="66" cy="118" rx="9" ry="13" ${W}/><ellipse cx="160" cy="118" rx="9" ry="13" ${W}/>
      <path d="M68 108c0-34 18-50 45-50s45 16 45 50c0 34-18 60-45 60s-45-26-45-60z" ${W}/>
      <path d="M70 98q4-14 14-18M156 98q-4-14-14-18" fill="none" stroke="${ink}" stroke-width="6" stroke-linecap="round"/>
      <path d="M86 92q9-8 18-2M122 90q9-6 18 2" fill="none" stroke="${ink}" stroke-width="5" stroke-linecap="round"/>
      <ellipse cx="96" cy="106" rx="5" ry="7" fill="${ink}"/><ellipse cx="130" cy="106" rx="5" ry="7" fill="${ink}"/><circle cx="98" cy="103" r="1.8" fill="#fff"/><circle cx="132" cy="103" r="1.8" fill="#fff"/>
      <path d="M113 110q10 10 0 16" fill="none" stroke="${ink}" stroke-width="4" stroke-linecap="round"/><circle cx="84" cy="128" r="6" fill="${gold}" opacity=".55"/><circle cx="144" cy="128" r="6" fill="${gold}" opacity=".55"/>
      <path d="M113 132c-8-4-18-2-22 4-3 4-8 3-9-1 0 8 8 10 14 7 6-2 11-6 17-6s11 4 17 6c6 3 14 1 14-7-1 4-6 5-9 1-4-6-14-8-22-4z" fill="${ink}"/>
      <path d="M94 142q19 18 38 0" fill="#fff" stroke="${ink}" stroke-width="4" stroke-linejoin="round"/><path d="M98 145h30" stroke="${ink}" stroke-width="2"/>
      <path d="M80 16h66l-4 52H84z" fill="${ink}"/><path d="M83 52h60l-1 12H84z" fill="${gold}"/><path d="M60 70q53-12 106 0 4 6-4 8-49-8-98 0-8-2-4-8z" fill="${ink}"/></svg>`;
  }

  // ---- page --------------------------------------------------------------------------------------------------------------
  function set(id, v) {
    if (id === 'from') S.from = +v;
    else { const n = Object.assign({}, S.choices, { [id]: v }); if (LS.blocked(norm(n))) return; S.choices = n; }
    render();
  }
  function render() {
    const r = result(S.choices, S.from);
    $('result').innerHTML = `Workers got <strong>${pct(r.end)}</strong> of income in ${LAST}, ${r.pp < 0 ? 'down' : 'up'} <strong>${pts(r.pp)} points</strong> from ${pct(r.start)} in ${r.y0}.`;
    $('chart').innerHTML = chart(r);
    $('choices').innerHTML = IDS.map(id => {
      const on = isActive(S.choices, id), cur = id === 'from' ? S.from : S.choices[id], e = on ? effects(S, id) : {}, a = ARGS[id][cur];
      return `<div class="choice"><label for="c-${id}">${SHORT[id]}</label><select id="c-${id}" data-id="${id}" ${on ? '' : 'disabled aria-describedby="a-' + id + '"'}>` +
        options(id).map(o => { const sel = String(o.v) === String(cur);
          return `<option value="${o.v}"${sel ? ' selected' : ''}${on && e[o.v] === null ? ' disabled' : ''}>${esc(o.label)}${on && !sel ? ` (${effShort(e[o.v])})` : ''}</option>`; }).join('') +
        `</select><p class="arg" id="a-${id}">${on ? `<b>For:</b> ${a[0]} <b>Against:</b> ${a[1]}` : 'Applies to the whole economy only.'}</p></div>`;
    }).join('');
    writeHash();
  }
  $('choices').addEventListener('change', e => { const s = e.target.closest('select'); if (!s) return; set(s.dataset.id, s.value); $('c-' + s.dataset.id).focus(); });
  $('reset').addEventListener('click', () => { S = { choices: Object.assign({}, LS.DEFAULTS), from: DEFAULT_FROM }; render(); });

  // ---- the walkthrough -----------------------------------------------------------------------------------------------------
  let step = -1, opener = null;
  const dlg = $('tour');
  const steps = () => IDS.filter(id => isActive(S.choices, id));
  function drawTour() {
    const list = steps(), r = result(S.choices, S.from); let body;
    if (step < 0) body = `<p class="tq">${LINES.intro}</p><div class="tnav"><button type="button" data-act="close">No thanks</button><button type="button" class="go" data-act="next">Let’s go</button></div>`;
    else if (step >= list.length) {
      const all = ALL.map(c => result(c, 1980).pp), down = all.filter(x => x < 0).length;
      body = `<p class="tq">There you have it: your labor share, built by you. Since ${r.y0} it ${r.pp < 0 ? 'fell' : 'rose'} ${pts(r.pp)} points. Since 1980, ${down === all.length ? `every one of the ${all.length} ways to measure it falls` : `${down} of the ${all.length} ways to measure it ${down === 1 ? 'falls' : 'fall'}`}.</p>
        <div class="tnav"><button type="button" data-act="back">Back</button><button type="button" class="go" data-act="close">Back to my chart</button></div>`;
    } else {
      const id = list[step], e = effects(S, id), cur = id === 'from' ? S.from : S.choices[id];
      body = `<p class="tstep">${step + 1} of ${list.length}: ${SHORT[id]}</p><p class="tq">${LINES[id]}</p><div class="topts" role="group" aria-label="${SHORT[id]}">` +
        options(id).map(o => { const a = ARGS[id][o.v], p = String(o.v) === String(cur);
          return `<button type="button" class="topt" data-v="${o.v}" aria-pressed="${p}"${e[o.v] === null ? ' disabled' : ''}><span class="tl"><b>${esc(o.label)}</b><span>${p ? 'your pick' : effLong(e[o.v])}</span></span>` +
            (p ? `<span><b>For:</b> ${a[0]}</span><span><b>Against:</b> ${a[1]}</span>` : `<span class="tpro">${a[0]}</span>`) + '</button>'; }).join('') +
        `</div><div class="tnav"><button type="button" data-act="back">Back</button><span class="tnow">Now: ${pct(r.end)} in ${LAST}, ${signed(r.pp)} pts since ${r.y0}</span><button type="button" class="go" data-act="next">${step === list.length - 1 ? 'Finish' : 'Next'}</button></div>`;
    }
    $('tour-body').innerHTML = body;
    $('tour-face').innerHTML = capital(step < 0 || step >= list.length ? 'present' : 'point');
    const f = $('tour-body').querySelector('.topt[aria-pressed=true]') || $('tour-body').querySelector('.go'); f && f.focus();
  }
  $('walk').addEventListener('click', () => { opener = $('walk'); step = -1; dlg.showModal(); drawTour(); });
  // The native dialog restores focus after 'close'; refocus the button one tick later so keyboard users land back on it.
  const closeTour = () => { dlg.close(); opener && opener.focus(); };
  dlg.addEventListener('close', () => { setTimeout(() => opener && document.activeElement === document.body && opener.focus(), 0); });
  dlg.addEventListener('click', e => {
    if (e.target === dlg) return closeTour();
    const b = e.target.closest('button'); if (!b || b.disabled) return;
    const act = b.dataset.act;
    if (act === 'close') return closeTour();
    if (act === 'next') step++; else if (act === 'back') step = Math.max(-1, step - 1);
    else if (b.classList.contains('topt')) { const id = steps()[step]; set(id, b.dataset.v); }
    drawTour();
  });

  $('face').innerHTML = capital('present');
  $('vintage').textContent = `BEA national accounts (annual, through ${META.bea_last_year}) and BLS data, retrieved ${META.retrieved_utc.slice(0, 10)}; run ${META.run_id}.`;
  $('count').textContent = ALL.length;
  render();
  let rt; addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => { $('chart').innerHTML = chart(result(S.choices, S.from)); }, 120); });
})();
