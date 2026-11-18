/* Shared core for the labor share mockups. Every number on screen comes from here, computed by the Lab piece's engine (piece.js) from
   data.js. Never type a number into HTML. Load order: data.js, ../../../content/lab/labor-share/piece.js, core.js. */
(function () {
  'use strict';
  const LS = window.LaborShare, D = window.LS_DATA, META = window.LS_META;
  const YEARS = D.years, LAST = YEARS[YEARS.length - 1];
  const STARTS = [1929, 1948, 1980, 2000];

  // Plain explanations, one per choice. What the choice is, why it matters for the trend. No verdicts.
  const EXPLAIN = {
    scope: 'Corporations are the cleanest place to look: no self-employed income to split, no imputed rent. But they are only about half the economy, and their weight in it changed.',
    props: 'The self-employed earn one lump that is part pay and part return on their tools. The tax data do not split it, so someone has to. The self-employed were a much bigger share of workers in 1950 than today, so this choice moves the early years most.',
    taxes: 'Sales, excise and property taxes are in GDP but are paid to no worker or owner. Splitting them in proportion is the same as leaving them out of the denominator.',
    housing: 'The accounts treat homeowners as landlords renting to themselves. That rent is almost all capital income, and it grew. Take housing out and the level rises.',
    govt: 'Government pays wages but books no profit, only depreciation. Its labor share is high and its size swung hard in the 1940s.',
    dep: 'Depreciation is income nobody can spend. Software and computers wear out faster than buildings, so as the capital stock shifted, gross capital income rose partly because of faster depreciation.',
    ipp: 'Since 1999, BEA counts software and R&D as investment, which adds capital income. Under the old rules they were costs. This matters most after 1980, when software spending took off.',
    income: 'GDP adds up spending; GDI adds up incomes. They should match and do not, by the statistical discrepancy.',
    from: 'Where you start matters as much as how you measure. The 1940s and early 1950s were unusual years.'
  };

  // Mr. Surplus, Esq., host of the guided version. He wants the decline to vanish. Lines by choice; {n} is filled by the page.
  const HOST = {
    intro: 'Good day! Surplus is the name, Operating Surplus. I hear people complain that workers get a shrinking slice of the national pie. Nonsense, I say. It all depends on how you measure it. Let me ask you a few questions, and we will measure it my way.',
    scope: 'First: whose income are we counting? I would start with the whole economy, but suit yourself.',
    props: 'Consider the plumber who owns her van. Her income is part wages, part return on the van. I say it is all profit! Bold, no?',
    taxes: 'Then there are sales taxes and property taxes, skimmed off the top before anyone is paid. Shall we put those on my side of the ledger?',
    housing: 'Homeowners, the accountants say, rent their houses to themselves. Imputed rent! Throw it out, I say.',
    govt: 'The government pays its clerks but turns no profit. Keep it in, or look at private business only?',
    dep: 'My machines wear out, you know. Is the depreciation really income? I would net it out.',
    ipp: 'Is a software program a machine, or an expense, like paper clips? The statisticians changed their minds in 1999.',
    income: 'A small matter: do we count what the nation spends, or what it earns? They never quite agree.',
    from: 'And finally, where shall our story begin? Choose carefully. I have a fondness for 1948.',
    end_down: 'Confound it. Even measured my way, labor’s share fell {n} points since {from}.',
    end_up: 'Ha! Measured my way, since {from} labor’s share actually rose {n} points. Do not look too closely at why.'
  };

  // ---- state in the URL hash, so every view is a link ----------------------------------------------------------------------------
  function readHash() {
    const p = new URLSearchParams(location.hash.slice(1)), ch = {};
    LS.CHOICES.forEach(c => { const v = p.get(c.id); if (v && c.options.some(o => o.v === v)) ch[c.id] = v; });
    const f = +p.get('from');
    return { choices: Object.assign({}, LS.DEFAULTS, ch), from: STARTS.includes(f) ? f : 1948 };
  }
  function writeHash(s) {
    const p = new URLSearchParams();
    LS.CHOICES.forEach(c => { if (s.choices[c.id] !== LS.DEFAULTS[c.id]) p.set(c.id, s.choices[c.id]); });
    if (s.from !== 1948) p.set('from', s.from);
    history.replaceState(null, '', p.toString() ? '#' + p : location.pathname + location.search);
  }

  // ---- computation ---------------------------------------------------------------------------------------------------------------
  const memo = new Map();
  // Corporate scopes ignore total-only choices; normalise so equivalent choices share one key.
  function norm(ch) {
    const c = Object.assign({}, LS.DEFAULTS, ch);
    if (c.scope !== 'total') LS.CHOICES.forEach(x => { if (x.totalOnly) c[x.id] = LS.DEFAULTS[x.id]; });
    return c;
  }
  const key = ch => LS.CHOICES.map(c => ch[c.id]).join('|');
  function series(ch) {
    const c = norm(ch), k = key(c);
    if (LS.blocked(c)) return null;
    if (!memo.has(k)) memo.set(k, LS.compute(D, c));
    return memo.get(k);
  }
  // Every distinct allowed path (200).
  const ALL = (() => {
    const out = [], seen = new Set();
    (function rec(i, ch) {
      if (i === LS.CHOICES.length) { const c = norm(ch), k = key(c); if (!seen.has(k) && !LS.blocked(c)) { seen.add(k); out.push(c); } return; }
      LS.CHOICES[i].options.forEach(o => rec(i + 1, Object.assign({}, ch, { [LS.CHOICES[i].id]: o.v })));
    })(0, {});
    return out;
  })();

  function firstYear(vals, from) { for (let i = 0; i < YEARS.length; i++) if (YEARS[i] >= from && vals[i] !== null) return YEARS[i]; return null; }
  function at(vals, y) { const i = YEARS.indexOf(y); return i < 0 ? null : vals[i]; }
  // Raw change in percentage points from the first available year at or after `from` to the last year.
  function result(ch, from) {
    const v = series(ch); if (!v) return null;
    const y0 = firstYear(v, from);
    return { vals: v, y0, start: at(v, y0), end: at(v, LAST), pp: (at(v, LAST) - at(v, y0)) * 100,
             linear: LS.change(YEARS, v, y0, LAST, 'linear'), hp: LS.change(YEARS, v, y0, LAST, 'hp') };
  }
  // What switching one choice would do to the change, holding everything else: { optionValue: delta pp | null if blocked }.
  function effects(state, id) {
    const base = result(state.choices, state.from), out = {};
    if (id === 'from') { STARTS.forEach(f => { const r = result(state.choices, f); out[f] = r.pp - base.pp; }); return out; }
    LS.CHOICES.find(c => c.id === id).options.forEach(o => {
      const r = result(Object.assign({}, state.choices, { [id]: o.v }), state.from);
      out[o.v] = r ? r.pp - base.pp : null;
    });
    return out;
  }
  // Envelope of all 200 paths, by year.
  const ENV = YEARS.map((y, i) => { let lo = Infinity, hi = -Infinity;
    ALL.forEach(c => { const v = series(c)[i]; if (v !== null) { lo = Math.min(lo, v); hi = Math.max(hi, v); } }); return [lo, hi]; });
  function allChanges(from) { return ALL.map(c => ({ c, r: result(c, from) })); }
  // Mr. Surplus's suggestion: the option that makes the decline smallest from here (greedy).
  function surplusPick(state, id) {
    const e = effects(state, id); let best = null;
    Object.keys(e).forEach(k => { if (e[k] !== null && (best === null || e[k] > e[best] + 1e-9)) best = k; });
    return id === 'from' ? +best : best;
  }
  function isActive(ch, id) { return id === 'from' || LS.active(norm(ch)).includes(id); }
  function bls(ch, from) {   // BLS nonfarm business index rescaled to the chosen series in the first common year (as Karabarbounis does)
    const v = series(ch), b = D.series.bls_nfb; let y0 = null;
    for (let i = 0; i < YEARS.length; i++) if (YEARS[i] >= from && v[i] !== null && b[i] !== null) { y0 = i; break; }
    if (y0 === null) return null;
    return b.map(x => x === null ? null : x * v[y0] / b[y0]);
  }

  // ---- formatting ----------------------------------------------------------------------------------------------------------------
  const pct = x => (x * 100).toFixed(1) + '%';
  const pts = x => Math.abs(x).toFixed(1);
  const signed = x => (x > 0.05 ? '+' : x < -0.05 ? '−' : '±') + Math.abs(x).toFixed(1);
  const optLabel = (id, v) => id === 'from' ? String(v) : LS.CHOICES.find(c => c.id === id).options.find(o => o.v === v).label;

  // ---- SVG line chart ------------------------------------------------------------------------------------------------------------
  // opts: { w, h, from, lines: [{vals, cls}], band: bool, mark: {y0} , yPad, m: margins, tickEvery }
  function chart(opts) {
    const w = opts.w || 760, h = opts.h || 380, m = Object.assign({ t: 16, r: 48, b: 34, l: 46 }, opts.m || {});
    const from = opts.from, xs = YEARS.filter(y => y >= from);
    const idx = YEARS.indexOf(xs[0]);
    let lo = Infinity, hi = -Infinity;
    for (let i = idx; i < YEARS.length; i++) { lo = Math.min(lo, ENV[i][0]); hi = Math.max(hi, ENV[i][1]); }
    lo = Math.floor(lo * 20) / 20; hi = Math.ceil(hi * 20) / 20;
    const X = y => m.l + (y - xs[0]) / (LAST - xs[0]) * (w - m.l - m.r), Y = v => m.t + (hi - v) / (hi - lo) * (h - m.t - m.b);
    const path = vals => { let d = '', pen = false;
      for (let i = idx; i < YEARS.length; i++) { const v = vals[i]; if (v === null) { pen = false; continue; } d += (pen ? 'L' : 'M') + X(YEARS[i]).toFixed(1) + ' ' + Y(v).toFixed(1); pen = true; }
      return d; };
    let s = `<svg viewBox="0 0 ${w} ${h}" role="img" aria-label="${opts.label || 'Labor share by year'}">`;
    const step = (hi - lo) > 0.3 ? 0.1 : 0.05;
    for (let v = lo; v <= hi + 1e-9; v += step) s += `<line class="g" x1="${m.l}" x2="${w - m.r}" y1="${Y(v)}" y2="${Y(v)}"/><text class="t" x="${m.l - 8}" y="${Y(v) + 4}" text-anchor="end">${Math.round(v * 100)}%</text>`;
    const every = opts.tickEvery || ((LAST - xs[0]) > 60 ? 20 : 10);
    xs.forEach(y => { if (y % every === 0 || y === xs[0]) s += `<text class="t" x="${X(y)}" y="${h - m.b + 20}" text-anchor="middle">${y}</text>`; });
    s += `<line class="axis" x1="${m.l}" x2="${w - m.r}" y1="${h - m.b}" y2="${h - m.b}"/>`;
    if (opts.band) { let up = '', dn = '';
      for (let i = idx; i < YEARS.length; i++) up += (up ? 'L' : 'M') + X(YEARS[i]).toFixed(1) + ' ' + Y(ENV[i][1]).toFixed(1);
      for (let i = YEARS.length - 1; i >= idx; i--) dn += 'L' + X(YEARS[i]).toFixed(1) + ' ' + Y(ENV[i][0]).toFixed(1);
      s += `<path class="band" d="${up}${dn}Z"/>`; }
    (opts.lines || []).forEach(l => { s += `<path class="${l.cls}" d="${path(l.vals)}"/>`; });
    (opts.dots || []).forEach(d => { if (d.v !== null) s += `<circle class="${d.cls}" cx="${X(d.y)}" cy="${Y(d.v)}" r="${d.r || 5}"/>` + (d.text ? `<text class="${d.tcls || 'dl'}" x="${X(d.y) + (d.dx || 0)}" y="${Y(d.v) + (d.dy || 0)}" text-anchor="${d.anchor || 'start'}">${d.text}</text>` : ''); });
    return s + '</svg>';
  }

  const vintage = () => `BEA NIPA annual accounts through ${META.bea_last_year}; BLS CPS and productivity data. Retrieved ${META.retrieved_utc.slice(0, 10)}, run ${META.run_id}.`;

  window.LSM = { LS, D, META, YEARS, LAST, STARTS, EXPLAIN, HOST, ALL, ENV, readHash, writeHash, series, result, effects, allChanges,
                 surplusPick, isActive, bls, chart, pct, pts, signed, optLabel, vintage, norm };
})();
