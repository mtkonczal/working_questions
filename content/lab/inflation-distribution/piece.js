/* Weighted inflation distribution. Everything is computed in the browser from the inlined
 * schema 2 artifact (no fetch, so the page works from disk), following slice_reference() in R/export.R:
 *  - base-period weights at month t-k+weight_offset (CPI offset 1, PCE 0), renormalized over included items
 *  - CPI: unadjusted for 12 months; adjusted where both endpoints exist, else unadjusted, for 1/3/6
 *  - both published endpoints must exist and be positive; a base weight > 0 is required
 *  - a slice is unavailable below 90% covered base-period weight
 *  - a base weight month with no published weights at all falls back to the latest earlier month with weights
 * No interpolation, no bridging.
 */
const InflationMath = (() => {
  const WEIGHT_FLOOR = 0.90;
  const EDGES = [-Infinity, ...Array.from({length: 31}, (_, i) => Math.round((-0.10 + 0.01 * i) * 1e10) / 1e10), Infinity];
  const NBINS = EDGES.length - 1;
  const ok = v => Number.isFinite(v) && v > 0;
  const rateOf = (num, den, k) => Math.pow(num / den, 12 / k) - 1;

  function pick(m, it, pos, bp, k) {
    const at = sid => sid == null ? null : [m.index[sid][pos], m.index[sid][bp]];
    const u = at(it.unadjusted), a = at(it.adjusted), good = v => v && ok(v[0]) && ok(v[1]);
    if (m.series_rule === 'single') return good(a) ? {v: a, type: 'adjusted'} : null;
    if (k === 12) return good(u) ? {v: u, type: 'unadjusted'} : null;
    if (good(a)) return {v: a, type: 'adjusted'};
    if (good(u)) return {v: u, type: 'unadjusted'};
    return null;
  }
  const leafItems = m => m._leaves || (m._leaves = m.items.filter(i => i.kind !== 'headline'));

  const hasWeights = (m, i) => { const t = m.weight_total[i]; return t != null && Number.isFinite(t); };
  // Items in the slice ending at grid position `pos`. Base weight month = t-k+offset. When that month has no
  // published weights at all, use the most recent EARLIER month that has them (never a later one); an item
  // missing inside a month that has weights is just excluded. baseTotal is NaN when no weights exist.
  function sliceItems(m, pos, k) {
    const n = m.months.length, bp = pos - k, wReq = pos - k + m.weight_offset;
    const out = {items: [], pos, bp, wp: wReq, wpRequested: wReq, baseTotal: NaN};
    if (pos < 0 || pos >= n || bp < 0 || wReq < 0 || wReq >= n) return out;
    let wp = wReq; while (wp >= 0 && !hasWeights(m, wp)) wp--;
    out.wp = wp; if (wp < 0) return out;
    out.baseTotal = m.weight_total[wp];
    let sum = 0;
    for (const it of leafItems(m)) {
      const w0 = m.weights[it.id][wp];
      if (!(Number.isFinite(w0) && w0 > 0)) continue;
      const sv = pick(m, it, pos, bp, k);
      if (!sv) continue;
      const rate = rateOf(sv.v[0], sv.v[1], k);
      if (!Number.isFinite(rate)) throw Error('Non-finite computed index ratio');
      out.items.push({id: it.id, name: it.name, rate, series: sv.type, baseWeight: w0}); sum += w0;
    }
    for (const x of out.items) x.weight = x.baseWeight / sum;
    out.sumBase = sum;
    return out;
  }
  function headline(m, pos, k) {
    const bp = pos - k; if (pos < 0 || bp < 0 || pos >= m.months.length) return NaN;
    const sid = (m.series_rule === 'single' || k < 12) ? m.headline.adjusted : m.headline.unadjusted;
    const a = m.index[sid][pos], b = m.index[sid][bp];
    return ok(a) && ok(b) ? rateOf(a, b, k) : NaN;
  }
  // Lower weighted median: first item (sorted by rate, stable) whose cumulative weight reaches 0.5.
  function weightedMedian(rates, w) {
    const o = rates.map((_, i) => i).sort((a, b) => rates[a] - rates[b] || a - b); let c = 0;
    for (const i of o) { c += w[i]; if (c >= 0.5 - 1e-12) return rates[i]; }
    return NaN;
  }
  // Symmetric weighted trimmed mean; boundary items are cut fractionally.
  function trimmedMean(rates, w, trim) {
    const o = rates.map((_, i) => i).sort((a, b) => rates[a] - rates[b] || a - b);
    let hi = 0, num = 0, den = 0;
    for (const i of o) {
      const lo = hi; hi += w[i];
      const keep = Math.max(0, Math.min(hi, 1 - trim) - Math.max(lo, trim));
      num += keep * rates[i]; den += keep;
    }
    return den > 0 ? num / den : NaN;
  }
  function binOf(x) { let b = 0; while (b + 1 < NBINS && EDGES[b + 1] <= x) b++; return b; }

  // opts: {threshold (decimal), trim (decimal per tail), mode: 'spend'|'count'}
  function sliceStats(m, pos, k, opts = {}) {
    const threshold = opts.threshold ?? 0.03, trim = opts.trim ?? 0.25, mode = opts.mode ?? 'spend';
    const s = sliceItems(m, pos, k), items = s.items, n = items.length;
    const covered = n && Number.isFinite(s.baseTotal) && s.baseTotal > 0 ? s.sumBase / s.baseTotal : 0;
    const w = items.map(x => mode === 'count' ? 1 / n : x.weight), rates = items.map(x => x.rate);
    const r = {pos, window: k, items, nItems: n, covered, available: covered >= WEIGHT_FLOOR, headline: headline(m, pos, k),
      baseTotal: s.baseTotal, wp: s.wp, wpRequested: s.wpRequested, bp: s.bp, mode, w,
      weightMonth: s.wp >= 0 && s.wp < m.months.length ? m.months[s.wp] : null,
      weightMonthRequested: s.wpRequested >= 0 && s.wpRequested < m.months.length ? m.months[s.wpRequested] : null};
    r.weightFallback = r.weightMonth != null && r.weightMonth !== r.weightMonthRequested;
    r.weightedMean = n ? rates.reduce((a, x, i) => a + w[i] * x, 0) : NaN;
    r.weightedMedian = n ? weightedMedian(rates, w) : NaN;
    r.trimmedMean = n ? trimmedMean(rates, w, trim) : NaN;
    r.nAbove = rates.filter(x => x > threshold).length;
    r.shareAbove = n ? items.reduce((a, x, i) => a + (x.rate > threshold ? x.weight : 0), 0) : NaN;       // spending share
    r.shareAboveSel = n ? items.reduce((a, x, i) => a + (x.rate > threshold ? w[i] : 0), 0) : NaN;         // share under the chosen weighting
    r.hist = {count: new Array(NBINS).fill(0), share: new Array(NBINS).fill(0)};
    items.forEach((x, i) => { const b = binOf(x.rate); x.bin = b; r.hist.count[b]++; r.hist.share[b] += w[i]; });
    return r;
  }
  // Plain-language reason a slice cannot be shown.
  function reason(m, st, k) {
    if (st.pos - k < 0) return `There is no price history ${k} months before ${m.months[st.pos]}.`;
    if (st.weightMonth == null) return `Missing weights: no expenditure weights were published at or before the base month (${st.weightMonthRequested ?? 'outside the history'}).`;
    if (st.nItems === 0) return 'Missing prices: no item has published prices at both ends of this window.';
    return `Missing prices: only ${(100 * st.covered).toFixed(1)} percent of the basket has published prices at both ends of the window (minimum 90 percent).`;
  }
  // Which weights a slice used, in words; empty when the requested month was used.
  function weightNote(st) {
    return st.weightFallback ? `No weights were published for ${st.weightMonthRequested}, so weights from the latest earlier month with weights, ${st.weightMonth}, are used.` : '';
  }

  // ---- density: copied from piece.js (R density.default compatibility), with weights added to the binning ----
  function quantile(a, p) { const h = (a.length - 1) * p, i = Math.floor(h); return a[i] + (h - i) * ((a[i + 1] ?? a[i]) - a[i]); }
  function bandwidth(a) {
    if (a.length < 2) throw Error('At least two items are required.');
    const mean = a.reduce((s, x) => s + x, 0) / a.length;
    const sd = Math.sqrt(a.reduce((s, x) => s + (x - mean) ** 2, 0) / (a.length - 1));
    let lo = Math.min(sd, (quantile(a, .75) - quantile(a, .25)) / 1.34);
    if (!lo) lo = sd || Math.abs(a[0]) || 1;
    return .9 * lo * a.length ** (-.2);
  }
  // Spending-weighted bandwidth: Silverman's rule 0.9 * min(sd_w, IQR_w / 1.34) * n_eff^(-1/5) with
  //   sd_w   = sqrt( sum w (x - mean_w)^2 / (1 - sum w^2) )   (unbiased for reliability weights),
  //   IQR_w  from weighted quartiles interpolated at cumulative-weight midpoints (clamped at the ends),
  //   n_eff  = 1 / sum w^2 (Kish effective sample size).
  // Equal weights reproduce the unweighted sd and n; quartiles differ slightly from R's type 7.
  function bandwidthWeighted(a, w) {
    const sw2 = w.reduce((s, x) => s + x * x, 0), neff = 1 / sw2;
    if (neff < 2) throw Error('At least two effective items are required.');
    const mean = a.reduce((s, x, i) => s + w[i] * x, 0), sd = Math.sqrt(a.reduce((s, x, i) => s + w[i] * (x - mean) ** 2, 0) / (1 - sw2));
    const cum = []; let c = 0; w.forEach(x => { cum.push(c + x / 2); c += x; });
    const q = p => { if (p <= cum[0]) return a[0]; if (p >= cum[cum.length - 1]) return a[a.length - 1];
      let i = 0; while (cum[i + 1] < p) i++; return a[i] + (p - cum[i]) / (cum[i + 1] - cum[i]) * (a[i + 1] - a[i]); };
    let lo = Math.min(sd, (q(.75) - q(.25)) / 1.34); if (!lo) lo = sd || Math.abs(a[0]) || 1;
    return .9 * lo * neff ** (-.2);
  }
  function gauss(z, bw) { return Math.exp(-.5 * (z / bw) ** 2) / (Math.sqrt(2 * Math.PI) * bw); }
  // values and weights (weights sum to 1). weightedBw: use the weighted rule above (spending weights); otherwise bw.nrd0 of the values.
  function density(values, weights, from, to, weightedBw = false) {
    const idx = values.map((_, i) => i).sort((x, y) => values[x] - values[y]);
    const a = idx.map(i => values[i]), wt = idx.map(i => weights[i]);
    const bw = weightedBw ? bandwidthWeighted(a, wt) : bandwidth(a), n = 512, lo = from - 4 * bw, up = to + 4 * bw, step = (up - lo) / (n - 1);
    const bins = new Float64Array(2 * n), k = new Float64Array(2 * n);
    a.forEach((x, j) => { const pos = (x - lo) / step, i = Math.floor(pos), f = pos - i;
      if (i >= 0 && i < n) bins[i] += (1 - f) * wt[j];
      if (i + 1 >= 0 && i + 1 < n) bins[i + 1] += f * wt[j]; });
    for (let i = 0; i < 2 * n; i++) k[i] = gauss((i <= n ? i : i - 2 * n) * step, bw);
    const y = new Float64Array(n);
    for (let i = 0; i < n; i++) { let s = 0; for (let j = 0; j < n; j++) if (bins[j]) s += bins[j] * k[(j - i + 2 * n) % (2 * n)]; y[i] = Math.max(0, s); }
    const xs = [], ys = [];
    for (let i = 0; i < n; i++) { const x = from + (to - from) * i / (n - 1), pos = (x - lo) / step, j = Math.floor(pos), f = pos - j;
      xs.push(x); ys.push(y[j] + f * (y[j + 1] - y[j])); }
    return {x: xs, y: ys, bw};
  }
  return {WEIGHT_FLOOR, EDGES, NBINS, sliceItems, sliceStats, headline, weightedMedian, trimmedMean, reason, weightNote, density, bandwidth, bandwidthWeighted};
})();
if (typeof module !== 'undefined' && module.exports) module.exports = InflationMath;

if (typeof document !== 'undefined') (async () => {
  const $ = id => document.getElementById(id);
  const pct = (x, d = 1) => Number.isFinite(x) ? (100 * x).toFixed(d) + '%' : 'n/a';
  const monthName = ym => new Date(ym + '-01T12:00:00Z').toLocaleDateString('en-US', {month: 'long', year: 'numeric', timeZone: 'UTC'});
  let data, meta;
  try {
    data = JSON.parse($('distribution-data').textContent); meta = JSON.parse($('metadata-data').textContent);
    if (data.schema !== 2 || meta.schema !== 2) throw Error('expected schema 2');
  } catch (e) { $('s1').textContent = 'The data could not be read: ' + e.message; return; }
  const src = meta.sources;
  $('vintage').textContent = ['CPI', 'PCE'].map(k => `${k} through ${monthName(src[k].reference_month)} (retrieved ${src[k].retrieved_utc.slice(0, 10)})`).join(' \u00b7 ');

  const state = {measure: 'CPI', k: 12, pos: null, mode: 'spend', thr: 3, trim: 25, cmp: '', bin: null};
  const M = () => data.measures[state.measure];
  const opts = () => ({threshold: state.thr / 100, trim: state.trim / 100, mode: state.mode});
  const latestAvailable = () => { const m = M(); for (let p = m.months.length - 1; p >= 0; p--) if (InflationMath.sliceStats(m, p, state.k, opts()).available) return p; return m.months.length - 1; };

  function fillMonths(keep) {
    const m = M(); let h = '', c = '<option value="">none</option>';
    for (let i = m.months.length - 1; i >= 0; i--) { h += `<option value="${i}">${m.months[i]}</option>`; c += `<option value="${i}">${m.months[i]}</option>`; }
    $('month').innerHTML = h; $('cmp').innerHTML = c;
    state.pos = keep != null ? keep : latestAvailable(); state.cmp = '';
    $('month').value = state.pos; $('cmp').value = '';
  }
  function bindControls() {
    $('measure').onchange = e => { const old = M().months[state.pos]; state.measure = e.target.value; const j = M().months.indexOf(old);
      fillMonths(j >= 0 ? j : null); state.bin = null; render(); };
    $('month').onchange = e => { state.pos = +e.target.value; state.bin = null; render(); };
    $('window').onchange = e => { state.k = +e.target.value; state.bin = null; render(); };
    $('mode').onchange = e => { state.mode = e.target.value; render(); };
    $('thr').oninput = e => { const v = +e.target.value; if (Number.isFinite(v)) { state.thr = v; render(); } };
    $('trim').oninput = e => { const v = +e.target.value; if (Number.isFinite(v) && v >= 0 && v < 50) { state.trim = v; render(); } };
    $('cmp').onchange = e => { state.cmp = e.target.value; render(); };
  }

  const W = () => Math.max(560, Math.min(980, $('charts').clientWidth || 900));
  const mg = {l: 54, r: 16, t: 14, b: 34};
  function svgIn(id, h) { const w = W(); const s = d3.select('#' + id); s.selectAll('*').remove(); s.attr('viewBox', `0 0 ${w} ${h}`).attr('width', '100%'); return {s, w, h}; }

  function histogram(cur, cmp) {
    const {s, w, h} = svgIn('hist', 280); const nb = InflationMath.NBINS, innerW = w - mg.l - mg.r, innerH = h - mg.t - mg.b;
    if (!cur.available) { s.append('text').attr('x', mg.l).attr('y', 40).text('Histogram not shown: slice unavailable.'); return; }
    const val = (st, b) => state.mode === 'count' ? st.hist.count[b] : 100 * st.hist.share[b];
    const maxv = d3.max([...Array(nb).keys()], b => Math.max(val(cur, b), cmp && cmp.available ? val(cmp, b) : 0)) || 1;
    const x = b => mg.l + innerW * b / nb, y = d3.scaleLinear([0, maxv * 1.08], [h - mg.b, mg.t]).nice();
    const bw = innerW / nb;
    s.append('g').attr('transform', `translate(${mg.l},0)`).call(d3.axisLeft(y).ticks(5).tickFormat(d => state.mode === 'count' ? d : d + '%')).call(g => g.select('.domain').remove());
    s.selectAll('rect.bar').data([...Array(nb).keys()]).join('rect').attr('class', 'bar').attr('x', b => x(b) + 1).attr('width', bw - 2)
      .attr('y', b => y(val(cur, b))).attr('height', b => Math.max(0, y(0) - y(val(cur, b))))
      .attr('fill', b => state.bin === b ? '#c2410c' : (b === 0 || b === nb - 1 ? '#8aa0b5' : '#2f5d8a')).style('cursor', 'pointer')
      .on('click', (e, b) => { state.bin = state.bin === b ? null : b; render(); });
    if (cmp && cmp.available) {
      const pts = [...Array(nb).keys()].map(b => [x(b), y(val(cmp, b))]); pts.push([x(nb), pts[nb - 1][1]]);
      s.append('path').attr('d', d3.line().curve(d3.curveStepAfter)(pts)).attr('fill', 'none').attr('stroke', '#111').attr('stroke-width', 1.6).attr('stroke-dasharray', '4 2');
    }
    const tx = state.thr; if (tx >= -10 && tx <= 20) s.append('line').attr('x1', x(tx + 11)).attr('x2', x(tx + 11)).attr('y1', mg.t).attr('y2', h - mg.b).attr('stroke', '#b91c1c').attr('stroke-dasharray', '3 3');
    const ticks = [[0.5, '<-10%'], ...[-5, 0, 5, 10, 15].map(e => [e + 11, e + '%']), [nb - 0.5, '20%+']];
    s.selectAll('text.tk').data(ticks).join('text').attr('class', 'tk').attr('x', d => x(d[0])).attr('y', h - 14).attr('text-anchor', 'middle').attr('font-size', 11).text(d => d[1]);
    s.append('text').attr('x', w - mg.r).attr('y', h - 2).attr('text-anchor', 'end').attr('font-size', 11).text('annualized change; end bins are open (below -10%, 20% and above)');
  }

  function itemList(cur) {
    const el = $('items'); if (state.bin == null || !cur.available) { el.innerHTML = '<p class="hint">Click a bar to list the items in it.</p>'; return; }
    const rows = cur.items.filter(x => x.bin === state.bin).sort((a, b) => b.weight - a.weight);
    const lo = InflationMath.EDGES[state.bin], hi = InflationMath.EDGES[state.bin + 1];
    const lab = (lo === -Infinity ? 'below -10%' : hi === Infinity ? '20% and above' : `${(100 * lo).toFixed(0)}% to ${(100 * hi).toFixed(0)}%`);
    el.innerHTML = `<h3>${rows.length} items in the bin ${lab}</h3>` + (rows.length ? '<table><tr><th>Item</th><th>Rate</th><th>Weight (share of covered basket)</th></tr>' +
      rows.map(x => `<tr><td>${x.name}</td><td>${pct(x.rate)}</td><td>${pct(x.weight, 2)}</td></tr>`).join('') + '</table>' : '');
  }

  function series(cur) {
    const {s, w, h} = svgIn('ts', 220), m = M(), innerW = w - mg.l - mg.r;
    const pts = m.months.map((_, p) => { const st = InflationMath.sliceStats(m, p, state.k, opts());
      return {p, v: st.available ? (state.mode === 'count' ? st.nAbove : 100 * st.shareAbove) : null}; });
    const x = d3.scaleLinear([0, m.months.length - 1], [mg.l, w - mg.r]);
    const ymax = state.mode === 'count' ? d3.max(pts, d => d.v) || 1 : 100, y = d3.scaleLinear([0, ymax], [h - mg.b, mg.t]).nice();
    s.append('g').attr('transform', `translate(${mg.l},0)`).call(d3.axisLeft(y).ticks(5).tickFormat(d => state.mode === 'count' ? d : d + '%')).call(g => g.select('.domain').remove());
    const yrs = m.months.map((l, i) => [l, i]).filter(d => d[0].endsWith('-01') && (+d[0].slice(0, 4)) % 5 === 0);
    s.selectAll('text.yr').data(yrs).join('text').attr('class', 'yr').attr('x', d => x(d[1])).attr('y', h - 14).attr('text-anchor', 'middle').attr('font-size', 11).text(d => d[0].slice(0, 4));
    s.append('path').attr('d', d3.line().defined(d => d.v != null).x(d => x(d.p)).y(d => y(d.v))(pts)).attr('fill', 'none').attr('stroke', '#2f5d8a').attr('stroke-width', 1.6);
    s.append('line').attr('x1', x(state.pos)).attr('x2', x(state.pos)).attr('y1', mg.t).attr('y2', h - mg.b).attr('stroke', '#c2410c');
    const un = pts.filter(d => d.v == null).length;
    s.append('text').attr('x', w - mg.r).attr('y', h - 2).attr('text-anchor', 'end').attr('font-size', 11).text(`${un} of ${pts.length} months unavailable (gaps)`);
  }

  function densityChart(cur, cmp) {
    const {s, w, h} = svgIn('dens', 240); $('densnote').textContent = '';
    if (!cur.available || cur.nItems < 2) { s.append('text').attr('x', mg.l).attr('y', 40).text('Density not shown: slice unavailable.'); return; }
    const wb = state.mode === 'spend', from = -0.10, to = 0.20, d1 = InflationMath.density(cur.items.map(x => x.rate), cur.w, from, to, wb);
    const d2 = cmp && cmp.available && cmp.nItems > 1 ? InflationMath.density(cmp.items.map(x => x.rate), cmp.w, from, to, wb) : null;
    const x = d3.scaleLinear([from, to], [mg.l, w - mg.r]), ymax = Math.max(d3.max(d1.y), d2 ? d3.max(d2.y) : 0);
    const y = d3.scaleLinear([0, ymax * 1.05], [h - mg.b, mg.t]);
    const line = d => d3.line().x((_, i) => x(d.x[i])).y(v => y(v))(d.y);
    s.append('path').attr('d', line(d1)).attr('fill', 'none').attr('stroke', '#2f5d8a').attr('stroke-width', 2);
    if (d2) s.append('path').attr('d', line(d2)).attr('fill', 'none').attr('stroke', '#111').attr('stroke-dasharray', '4 2');
    s.append('g').attr('transform', `translate(0,${h - mg.b})`).call(d3.axisBottom(x).ticks(7).tickFormat(d => (100 * d).toFixed(0) + '%'));
    $('densnote').textContent = `Gaussian kernel, bandwidth ${(100 * d1.bw).toFixed(2)} points; ${state.mode === 'count' ? 'each item counts once, bandwidth by the standard rule 0.9 x min(sd, IQR/1.34) x n^(-1/5)' : 'weighted by spending share; bandwidth by the same rule using the weighted sd and weighted quartiles and the effective sample size 1 / sum of squared weights'}. Shown from -10% to 20%.`;
  }

  function render() {
    const m = M(), cur = InflationMath.sliceStats(m, state.pos, state.k, opts());
    const cmp = state.cmp !== '' ? InflationMath.sliceStats(m, +state.cmp, state.k, opts()) : null;
    const lab = m.months[state.pos], win = `${state.k}-month change${state.k < 12 ? ', annualized' : ''}`;
    const modeTxt = state.mode === 'count' ? 'count-weighted' : 'spending-weighted';
    const wn = InflationMath.weightNote(cur);
    if (!cur.available) {
      $('s1').textContent = `${state.measure}, ${lab}, ${win}: not available. ${InflationMath.reason(m, cur, state.k)} ${wn}`;
      $('s2').textContent = '';
    } else {
      $('s1').innerHTML = `${state.measure}, ${lab}, ${win}: <b>${cur.nItems} items</b> covering <b>${(100 * cur.covered).toFixed(1)} percent</b> of the basket. Headline (published all-items index): <b>${pct(cur.headline)}</b>. Weighted median: <b>${pct(cur.weightedMedian)}</b>. Trimmed mean (${state.trim}% per tail): <b>${pct(cur.trimmedMean)}</b>. <span class="hint">(median and trimmed mean are ${modeTxt})</span>${wn ? ` <span class="warn">${wn}</span>` : ''}`;
      $('s2').innerHTML = `<b>${cur.nAbove} items</b> (${(100 * cur.shareAbove).toFixed(1)} percent of the basket) rose more than <b>${state.thr} percent</b>.`;
    }
    $('cmpnote').textContent = cmp ? (cmp.available ? `Dashed outline: ${m.months[+state.cmp]}, ${cmp.nItems} items, ${(100 * cmp.covered).toFixed(1)}% covered. ${InflationMath.weightNote(cmp)}` : `Comparison ${m.months[+state.cmp]} unavailable. ${InflationMath.reason(m, cmp, state.k)}`) : '';
    histogram(cur, cmp); itemList(cur); series(cur); densityChart(cur, cmp);
  }

  bindControls(); fillMonths(null); render();
  let t; window.addEventListener('resize', () => { clearTimeout(t); t = setTimeout(render, 150); });
})();
