/* Labor's Share of Income — Working Questions Data Visualization Lab.
   Part 1: UMD engine (tested against R/measures.R via tests/measures.test.cjs).
   Part 2: Quarterly interactive visualization with Concept A explore strip, Pro/Con Q&A, and Quick Builder. */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.LaborShare = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const DEFAULTS = { scope: 'total', props: 'share', taxes: 'split', housing: 'in', govt: 'in', dep: 'gross', ipp: 'capitalized', income: 'gdp' };

  const CHOICES = [
    { id: 'scope', q: 'Whose income are we splitting?',
      debate: 'Measure the whole economy, or focus only on corporations. Looking at corporations avoids guesses about self-employed owners and home equity, but leaves out roughly two-fifths of GDP.',
      options: [
        { v: 'total', label: 'The whole economy', who: 'Karabarbounis preferred',
          pro: 'Counts everyone who works, so it answers the economy-wide distribution question directly.',
          con: 'Forces judgment calls on self-employed pay, housing, and government.' },
        { v: 'corporate', label: 'Corporations only', who: 'BEA corporate value added',
          pro: 'No self-employed income to split and no imputed rent for homeowners. Every dollar is cleanly recorded as payroll or corporate return.',
          con: 'Covers only half to three-fifths of GDP, and that share grew over time, so shifts in business form can move the line.' },
        { v: 'nonfin', label: 'Nonfinancial corporations only', who: 'Common in macro work',
          pro: 'Drops banks and insurers, whose output is mostly interest margins and fees that are hard to measure.',
          con: 'Covers an even smaller slice of the economy and drops a sector where a lot of very high pay goes.' }
      ] },
    { id: 'props', q: 'A self-employed plumber owns her van. How much of her income is pay?', totalOnly: true,
      debate: 'Proprietors’ income blends an owner’s work with the return on their tools or business. Counting more of it as pay raises labor’s share today, but raises the 1940s and 1950s even more, when family farms and small shops were far more common.',
      options: [
        { v: 'share', label: 'Same split as everyone else', who: 'Karabarbounis preferred',
          pro: 'Assumes self-employed businesses split income between labor and capital just like the rest of the economy, so nobody has to guess a wage.',
          con: 'Because proprietors drop out of the ratio, the long-run decline of family farms and independent shops cannot move the line.' },
        { v: 'wage', label: 'Same wage as payroll workers (annual)', who: 'BLS method',
          pro: 'Credits each self-employed worker with the average wage of a payroll employee, matching the headline BLS approach.',
          con: 'Values 1948 farm hours at factory pay, pushing early labor share very high. Uses annual CPS counts through 2025.' },
        { v: 'most', label: 'Three-quarters is pay', who: 'Smith, Yagan, Zidar & Zwick (2019)',
          pro: 'Tax-return research finds about three-quarters of pass-through business profit reflects the owner’s own work and skill.',
          con: 'That estimate comes from modern high-earning pass-through owners (doctors, lawyers, consultants), not 1948 farmers.' },
        { v: 'half', label: 'Half is pay, half is profit', who: 'Rule of thumb',
          pro: 'A transparent middle ground that avoids extreme assumptions in either direction.',
          con: 'Arbitrary: the true split is very different for a family farm than for a solo consulting practice.' },
        { v: 'capital', label: 'None: count it all as profit', who: 'Lower bound',
          pro: 'The strictest accounting rule: only formal paychecks and benefits count as labor income.',
          con: 'A plumber’s income is mostly her work, not her van. Counting none of it as pay understates labor’s share.' },
        { v: 'labor', label: 'All of it: count it all as pay', who: 'Upper bound',
          pro: 'Treats self-employment as work, which most of it is.',
          con: 'Ignores the van, the farm, and the shop entirely, treating all sole-proprietor capital as wages.' }
      ] },
    { id: 'housing', q: 'Homeowners effectively rent their houses to themselves. Count it?', totalOnly: true,
      debate: 'National accounts count imputed homeowner rent as capital income. Matthew Rognlie (2015) argued that rising housing values drove most of the long-run rise in capital’s share. Critics counter that housing is real wealth earning a real return.',
      options: [
        { v: 'in', label: 'Yes, include housing', who: 'Karabarbounis',
          pro: 'A house is capital earning a return, and owning a home is owning capital. Rising home equity is part of how capital’s slice grew.',
          con: 'Most of it is imputed rent that no one writes a check for, making it sensitive to BEA rent estimates.' },
        { v: 'out', label: 'No, exclude housing (annual)', who: 'Rognlie (2015)',
          pro: 'Strips out home prices and land scarcity so you can see what is happening inside the business economy. Uses annual BEA Table 7.4.5 through 2025.',
          con: 'Leaves out a huge share of household wealth and real housing costs that families face.' }
      ] },
    { id: 'dep', q: 'Machines and software wear out. Count depreciation as income?',
      debate: 'Modern economies rely more on computers and software that wear out quickly than on factories that last decades. Subtracting depreciation (“net” income) shrinks the pie and raises labor’s share, because nobody can spend worn-out equipment.',
      options: [
        { v: 'gross', label: 'Gross (keep depreciation in)', who: 'Karabarbounis',
          pro: 'Worn-out equipment uses real resources, and firms decide on gross output. It also avoids estimating depreciation.',
          con: 'Fast-depreciating computers and software inflate capital’s gross slice without making owners richer.' },
        { v: 'net', label: 'Net (subtract depreciation)', who: 'Piketty; Rognlie; Bridgman',
          pro: 'Nobody can consume depreciation; net income is the pie that workers and owners actually divide.',
          con: 'Depreciation is modeled rather than directly observed, so net measures carry more estimation error.' }
      ] },
    { id: 'ipp', q: 'Is software and R&D an investment or a business cost?', totalOnly: true,
      debate: 'Before 1999, BEA treated software and R&D as routine business expenses. Today it counts them as capital investment, adding them to GDP and capital income. Koh, Santaeulàlia-Llopis, and Zheng (2020) showed that this accounting change explains a large share of the post-1980 drop.',
      options: [
        { v: 'capitalized', label: 'Investment (BEA rules since 1999)', who: 'BEA; Karabarbounis',
          pro: 'Software, patents, and research generate revenue for years just like physical machines, so they belong in capital.',
          con: 'Much of software and R&D is produced by salaried workers; capitalizing it turns a labor cost into recorded capital income.' },
        { v: 'expensed', label: 'A cost (pre-1999 accounting)', who: 'Koh, Santaeulàlia-Llopis & Zheng (2020)',
          pro: 'Shows how much of the measured drop came from an accounting revision rather than a change in paychecks.',
          con: 'Treating durable software platforms like office supplies hides real capital that companies built and profit from.' }
      ] },
    { id: 'taxes', q: 'Sales and property taxes come off the top. Who bears them?',
      debate: 'Taxes on production sit between what buyers pay at the register and what workers and owners divide. Leaving them in the denominator treats them as if they went to capital.',
      options: [
        { v: 'split', label: 'Take them off the top (split proportionally)', who: 'Karabarbounis',
          pro: 'Sales and property taxes go to neither workers nor owners, so removing them leaves the true pie being split.',
          con: 'Assumes labor and capital bear indirect taxes in exact proportion to their income shares.' },
        { v: 'capital', label: 'Leave them in the denominator', who: 'Plain GDP denominator',
          pro: 'Simplest possible formula: workers’ pay divided by everything the economy produces.',
          con: 'A state sales-tax hike shows up as a fall in labor’s share even if wages and profits did not budge.' }
      ] },
    { id: 'govt', q: 'Government makes no profit. Keep it in the economy-wide measure?', totalOnly: true,
      debate: 'National accounts value government output at cost—mostly payroll plus depreciation—so it books zero profit by definition. Keeping it in reflects all workers; removing it isolates private business.',
      options: [
        { v: 'in', label: 'Keep government in', who: 'Karabarbounis',
          pro: 'Government is a major employer; teachers, nurses, and public workers are part of how national income is divided.',
          con: 'Because government books no profit by accounting convention, changes in public-sector size mechanically tilt the ratio.' },
        { v: 'out', label: 'Private economy only', who: 'Private production view',
          pro: 'Focuses strictly on market businesses where wages and profits actually compete.',
          con: 'Government’s share of GDP swung sharply in the 1940s and 1950s, reshaping early baselines.' }
      ] },
    { id: 'income', q: 'Measure total output by spending (GDP) or by incomes earned (GDI)?', totalOnly: true,
      debate: 'In theory, total spending (GDP) equals total income (GDI). In practice they differ by a small statistical discrepancy, which nudges the ratio slightly in individual quarters.',
      options: [
        { v: 'gdp', label: 'Spending side (GDP)', who: 'Karabarbounis',
          pro: 'The standard denominator everyone recognizes and cites.',
          con: 'Pairs income-side wages on top with spending-side output on the bottom, so the statistical discrepancy creeps in.' },
        { v: 'gdi', label: 'Income side (GDI)', who: 'Income-side purists',
          pro: 'Takes both numerator and denominator from the exact same income accounts.',
          con: 'In practice it barely moves the long-run trend.' }
      ] }
  ];

  function blocked(ch) {
    if (ch.scope === 'total' && ch.dep === 'net' && ch.ipp === 'expensed')
      return 'Net of depreciation with R&D expensed needs depreciation on intellectual property alone, which the NIPA flat files do not carry.';
    return null;
  }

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
  function change(years, vals, from, to, method) {
    const { xs, ys } = window_(years, vals, from, to);
    if (xs.length < 2) return null;
    if (method === 'linear') { const l = linear(xs, ys); return (l.fit[l.fit.length - 1] - l.fit[0]) * 100; }
    if (method === 'hp') { const t = hp(ys, 100); return (t[t.length - 1] - t[0]) * 100; }
    return (ys[ys.length - 1] - ys[0]) * 100;
  }

  /* =========================================================
     Part 2: Browser Page (only runs when DOM is present)
     ========================================================= */
  if (typeof document !== 'undefined' && document.getElementById('ls-app')) {
    const COMP_A = JSON.parse(document.getElementById('components-data').textContent);
    const COMP_Q = JSON.parse(document.getElementById('quarterly-data').textContent);
    const META = JSON.parse(document.getElementById('metadata-data').textContent);
    const BLS = JSON.parse(document.getElementById('bls-data').textContent);

    const parseQuarter = qStr => {
      const y = +qStr.slice(0, 4), q = +qStr.slice(5);
      return { x: y + (q - 1) * 0.25, label: y + ' Q' + q };
    };

    const needsAnnual = ch => ch.scope === 'total' && (ch.housing === 'out' || ch.props === 'wage');

    function computeSeries(choices) {
      const ch = Object.assign({}, DEFAULTS, choices || {});
      if (blocked(ch)) ch.ipp = 'capitalized';

      if (!needsAnnual(ch)) {
        const S = COMP_Q.series, qs = COMP_Q.quarters, pts = [];
        for (let i = 0; i < qs.length; i++) {
          const v = k => { const x = S[k][i]; return x === null || x === undefined ? NaN : x; };
          let r;
          if (ch.scope === 'corporate' || ch.scope === 'nonfin') {
            const p = ch.scope === 'corporate' ? 'c_' : 'nfc_';
            let Y = v(p + 'gva');
            const CE = v(p + 'comp'), Tx = v(p + 'tax'), CFC = v(p + 'cfc');
            if (ch.dep === 'net') Y -= CFC;
            const D = ch.taxes === 'split' ? Y - Tx : Y;
            r = CE / D;
          } else {
            let Y = ch.income === 'gdp' ? v('gdp') : v('gdi');
            let CE = v('comp'), Tx = v('tax') - v('sub'), PI = v('prop'), CFC = v('cfc');
            if (ch.govt === 'out') { Y -= v('g_gva'); CE -= v('g_comp'); CFC -= v('g_gva') - v('g_comp'); }
            if (ch.ipp === 'expensed') Y -= v('ipp_priv');
            if (ch.dep === 'net') Y -= CFC;
            const D = ch.taxes === 'split' ? Y - Tx : Y;
            r = ch.props === 'share' ? CE / (D - PI)
              : ch.props === 'capital' ? CE / D
              : ch.props === 'half' ? (CE + 0.5 * PI) / D
              : ch.props === 'most' ? (CE + 0.75 * PI) / D
              : (CE + PI) / D;
          }
          if (Number.isFinite(r)) {
            const pq = parseQuarter(qs[i]);
            pts.push({ x: pq.x, y: r * 100, label: pq.label });
          }
        }
        return { pts, freq: 'quarterly' };
      }

      const vals = compute(COMP_A, ch);
      const pts = [];
      COMP_A.years.forEach((yr, i) => {
        if (vals[i] !== null) pts.push({ x: yr + 0.5, y: vals[i] * 100, label: String(yr) });
      });
      return { pts, freq: 'annual' };
    }

    const SERIES_BLS = BLS.quarterly.map(d => ({ x: d[0] + (d[1] - 1) * 0.25, y: d[2], label: d[0] + ' Q' + d[1] }));
    // BEA nonfinancial corporate net labor share (net of depreciation only: nfc_comp / (nfc_gva - nfc_cfc))
    const SERIES_NFC_NET = computeSeries({ scope: 'nonfin', dep: 'net', taxes: 'capital' }).pts;

    const changeOver = (pts, startYear) => {
      const f = pts.filter(p => p.x >= startYear);
      if (f.length < 2) return null;
      return { first: f[0], last: f[f.length - 1], diff: f[f.length - 1].y - f[0].y };
    };
    const fmtSigned = n => (n >= 0 ? '+' : '−') + Math.abs(n).toFixed(1) + ' pp';
    const activeQs = ch => CHOICES.filter(q => !(q.totalOnly && ch.scope !== 'total'));

    const activeAnims = new WeakMap();

    function drawChart(svgEl, opts) {
      if (activeAnims.has(svgEl)) {
        cancelAnimationFrame(activeAnims.get(svgEl));
        activeAnims.delete(svgEl);
      }

      const W = 960, H = 370;
      const pad = { top: 20, right: 175, bottom: 32, left: 44 };
      const startYear = opts.startYear || 1980;
      const endYear = 2026.75;
      const plotW = W - pad.left - pad.right;
      const plotH = H - pad.top - pad.bottom;

      const visible = opts.series.filter(s => s.show !== false);
      const allPts = [];
      visible.forEach(s => s.pts.forEach(p => { if (p.x >= startYear) allPts.push(p.y); }));

      let yMin = allPts.length ? Math.floor((Math.min(...allPts) - 2.5) / 5) * 5 : 50;
      let yMax = allPts.length ? Math.ceil((Math.max(...allPts) + 2.5) / 5) * 5 : 75;
      if (yMax - yMin < 15) { yMin -= 2; yMax += 3; }

      const sx = x => pad.left + ((x - startYear) / (endYear - startYear)) * plotW;
      const sy = y => pad.top + ((yMax - y) / (yMax - yMin)) * plotH;

      const NS = svgEl.namespaceURI;
      const el = (tag, attrs, text) => {
        const n = document.createElementNS(NS, tag);
        if (attrs) Object.keys(attrs).forEach(k => n.setAttribute(k, attrs[k]));
        if (text !== undefined) n.textContent = text;
        return n;
      };

      svgEl.setAttribute('viewBox', `0 0 ${W} ${H}`);
      svgEl.replaceChildren();

      const clipId = 'clip-ls-main';
      const defs = el('defs');
      const clip = el('clipPath', { id: clipId });
      const clipRect = el('rect', {
        x: pad.left, y: pad.top - 8,
        width: opts.animate ? 0 : plotW + 10,
        height: plotH + 16
      });
      clip.appendChild(clipRect);
      defs.appendChild(clip);
      svgEl.appendChild(defs);

      const step = (yMax - yMin) > 30 ? 10 : 5;
      for (let y = Math.ceil(yMin / step) * step; y <= yMax; y += step) {
        const py = sy(y);
        svgEl.appendChild(el('line', { x1: pad.left, y1: py, x2: W - pad.right, y2: py, stroke: '#e6eeee', 'stroke-width': 1 }));
        svgEl.appendChild(el('text', { x: pad.left - 8, y: py + 4, 'text-anchor': 'end', fill: '#4e5c5e', 'font-size': 12.5, 'font-family': 'Jost, Arial, sans-serif' }, y + '%'));
      }

      const span = 2026 - startYear;
      const xStep = span > 20 ? 10 : 5;
      const firstTick = Math.ceil(startYear / xStep) * xStep;
      for (let yr = firstTick; yr <= 2025; yr += xStep) {
        const px = sx(yr);
        svgEl.appendChild(el('line', { x1: px, y1: H - pad.bottom, x2: px, y2: H - pad.bottom + 5, stroke: '#4e5c5e', 'stroke-width': 1 }));
        svgEl.appendChild(el('text', { x: px, y: H - pad.bottom + 20, 'text-anchor': 'middle', fill: '#4e5c5e', 'font-size': 12.5, 'font-family': 'Jost, Arial, sans-serif' }, String(yr)));
      }
      svgEl.appendChild(el('line', { x1: pad.left, y1: H - pad.bottom, x2: W - pad.right, y2: H - pad.bottom, stroke: '#16191d', 'stroke-width': 1.2 }));

      // Two-step plateau averages: {startYear}–00 (startYear..end) and 06–19 (2006..end),
      // both extending to the right edge with compact right-margin labels so the plot area stays completely clear.
      const avgFrom = startYear < 2000 ? startYear : 1980;
      const shortYr = y => String(y).slice(-2);
      const rightItems = [];
      const addPlateau = (s, xStart, sampleFrom, sampleTo, labelText, dash, opacity) => {
        const sample = s.pts.filter(p => p.x >= sampleFrom && p.x < sampleTo + 1);
        if (sample.length < 2) return;
        const avg = sample.reduce((acc, p) => acc + p.y, 0) / sample.length;
        const py = sy(avg);
        if (py < pad.top || py > H - pad.bottom) return;
        const x1 = sx(Math.max(startYear, xStart));
        const x2 = W - pad.right;
        if (x2 <= x1 + 8) return;
        svgEl.appendChild(el('line', {
          x1, y1: py, x2, y2: py,
          stroke: s.color, 'stroke-width': 2.0, 'stroke-dasharray': dash, 'stroke-opacity': opacity
        }));
        rightItems.push({
          kind: 'avg',
          rawY: py,
          y: py,
          halfTop: 8,
          halfBot: 8,
          x: W - pad.right + 12,
          color: s.color,
          text: `${labelText}: ${avg.toFixed(1)}%`
        });
      };

      visible.forEach(s => {
        if (!s.showAvg) return;
        if (startYear < 2000) {
          addPlateau(s, startYear, avgFrom, 2000, `${shortYr(avgFrom)}–00`, '3 4', 0.72);
        } else {
          addPlateau(s, startYear, 1980, 2000, '80–00', '3 4', 0.72);
        }
        if (startYear <= 2018) {
          addPlateau(s, Math.max(startYear, 2006), 2006, 2019, '06–19', '6 4', 0.78);
        }
      });

      const lineGroup = el('g', { 'clip-path': `url(#${clipId})` });
      svgEl.appendChild(lineGroup);

      const labels = [];
      visible.forEach(s => {
        const pts = s.pts.filter(p => p.x >= startYear);
        if (!pts.length) return;
        const d = pts.map((p, i) => (i ? 'L' : 'M') + sx(p.x).toFixed(1) + ',' + sy(p.y).toFixed(1)).join(' ');
        lineGroup.appendChild(el('path', {
          d, fill: 'none', stroke: s.color,
          'stroke-width': s.bold ? 4.2 : (s.muted ? 2.0 : 2.8),
          'stroke-opacity': s.muted ? 0.4 : 1,
          'stroke-linejoin': 'round', 'stroke-linecap': 'round'
        }));

        const last = pts[pts.length - 1];
        const endX = sx(last.x);
        const endDot = el('circle', {
          cx: endX, cy: sy(last.y), r: s.bold ? 5 : (s.muted ? 3 : 4),
          fill: s.color, 'fill-opacity': s.muted ? 0.5 : 1,
          opacity: opts.animate ? 0 : 1
        });
        if (opts.animate) endDot.classList.add('fade-end');
        svgEl.appendChild(endDot);

        const item = {
          kind: 'series',
          rawY: sy(last.y),
          y: sy(last.y),
          halfTop: 15,
          halfBot: 17,
          x: W - pad.right + 12,
          endX,
          name: s.label,
          val: last.y.toFixed(1) + '%',
          color: s.color,
          bold: !!s.bold,
          muted: !!s.muted,
          endDot,
          shown: !opts.animate
        };
        labels.push(item);
        rightItems.push(item);
      });

      // Unified collision resolution across all right-margin labels (series endpoints + plateau averages)
      rightItems.sort((a, b) => a.rawY - b.rawY);
      const padGap = 4;
      for (let i = 1; i < rightItems.length; i++) {
        const prev = rightItems[i - 1], cur = rightItems[i];
        const minSep = prev.halfBot + cur.halfTop + padGap;
        if (cur.y - prev.y < minSep) cur.y = prev.y + minSep;
      }
      const maxRightY = H - pad.bottom - 10;
      if (rightItems.length && rightItems[rightItems.length - 1].y + rightItems[rightItems.length - 1].halfBot > maxRightY) {
        rightItems[rightItems.length - 1].y = maxRightY - rightItems[rightItems.length - 1].halfBot;
        for (let i = rightItems.length - 2; i >= 0; i--) {
          const cur = rightItems[i], next = rightItems[i + 1];
          const minSep = cur.halfBot + next.halfTop + padGap;
          if (next.y - cur.y < minSep) cur.y = next.y - minSep;
        }
      }

      rightItems.forEach(item => {
        if (item.kind === 'avg') {
          if (Math.abs(item.y - item.rawY) > 5) {
            svgEl.appendChild(el('path', {
              d: `M${W - pad.right + 1},${item.rawY.toFixed(1)} L${W - pad.right + 9},${item.y.toFixed(1)}`,
              fill: 'none', stroke: item.color, 'stroke-width': 1, 'stroke-opacity': 0.55
            }));
          }
          svgEl.appendChild(el('text', {
            x: item.x, y: item.y + 4, fill: item.color,
            'font-size': 11.5, 'font-weight': 500, 'fill-opacity': 0.88,
            'font-family': 'Jost, Arial, sans-serif'
          }, item.text));
        } else {
          const targetOpacity = item.muted ? 0.55 : 1;
          const g = el('g', { opacity: opts.animate ? 0 : targetOpacity });
          if (opts.animate) g.classList.add('fade-end');
          g.appendChild(el('text', {
            x: item.x, y: item.y - 1, fill: item.color,
            'font-size': item.bold ? 13.5 : 12.5, 'font-weight': item.bold ? 700 : 600,
            'font-family': 'Jost, Arial, sans-serif'
          }, item.name));
          g.appendChild(el('text', {
            x: item.x, y: item.y + 14, fill: item.bold ? '#16191d' : '#4e5c5e',
            'font-size': item.bold ? 13 : 12, 'font-weight': item.bold ? 600 : 400,
            'font-family': 'Jost, Arial, sans-serif'
          }, item.val));
          svgEl.appendChild(g);
          item.labelGroup = g;
          item.targetOpacity = targetOpacity;
        }
      });

      if (opts.animate) {
        const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        const finishAll = () => {
          clipRect.setAttribute('width', plotW + 10);
          labels.forEach(lb => {
            lb.endDot.setAttribute('opacity', '1');
            lb.labelGroup.setAttribute('opacity', String(lb.targetOpacity));
            lb.shown = true;
          });
          if (opts.yearLiveEl) opts.yearLiveEl.textContent = `${startYear} Q1 – 2026 Q3`;
        };
        if (reduced) {
          finishAll();
        } else {
          const duration = 950;
          const startTime = performance.now();
          const tick = now => {
            const raw = Math.max(0, Math.min(1, (now - startTime) / duration));
            const eased = 1 - Math.pow(1 - raw, 2.0);
            const curW = Math.max(0, eased * (plotW + 10));
            clipRect.setAttribute('width', curW.toFixed(1));
            const curX = pad.left + curW;
            const curYr = Math.min(2026, Math.round(startYear + eased * (2026 - startYear)));
            if (opts.yearLiveEl) opts.yearLiveEl.textContent = raw < 1 ? String(curYr) : `${startYear} Q1 – 2026 Q3`;
            labels.forEach(lb => {
              if (!lb.shown && curX >= lb.endX - 2) {
                lb.endDot.setAttribute('opacity', '1');
                lb.labelGroup.setAttribute('opacity', String(lb.targetOpacity));
                lb.shown = true;
              }
            });
            if (raw < 1) activeAnims.set(svgEl, requestAnimationFrame(tick));
            else { finishAll(); activeAnims.delete(svgEl); }
          };
          activeAnims.set(svgEl, requestAnimationFrame(tick));
        }
      } else if (opts.yearLiveEl) {
        opts.yearLiveEl.textContent = `${startYear} Q1 – 2026 Q3`;
      }

      if (opts.readoutEl) {
        const guide = el('line', { x1: 0, y1: pad.top, x2: 0, y2: H - pad.bottom, stroke: '#16191d', 'stroke-width': 1, 'stroke-dasharray': '3 3', visibility: 'hidden' });
        svgEl.appendChild(guide);
        const hit = el('rect', { x: pad.left, y: pad.top, width: plotW, height: plotH, fill: 'transparent', style: 'cursor:crosshair' });
        svgEl.appendChild(hit);
        hit.addEventListener('mousemove', ev => {
          const rect = svgEl.getBoundingClientRect();
          const mx = ((ev.clientX - rect.left) / rect.width) * W;
          const rawX = startYear + ((mx - pad.left) / plotW) * (endYear - startYear);
          const snappedQ = Math.round(rawX * 4) / 4;
          const clamped = Math.max(startYear, Math.min(2026.5, snappedQ));
          const px = sx(clamped);
          guide.setAttribute('x1', px); guide.setAttribute('x2', px); guide.setAttribute('visibility', 'visible');
          const yr = Math.floor(clamped), qNum = Math.round((clamped - yr) * 4) + 1;
          const parts = [];
          visible.forEach(s => {
            let best = null, bestDist = 999;
            for (let i = 0; i < s.pts.length; i++) {
              const dist = Math.abs(s.pts[i].x - clamped);
              if (dist < bestDist) { bestDist = dist; best = s.pts[i]; }
            }
            if (best && bestDist <= 0.6) parts.push(`${s.label}: <strong>${best.y.toFixed(1)}%</strong>`);
          });
          opts.readoutEl.innerHTML = parts.length ? `<strong>${yr} Q${qNum}</strong> &nbsp; ${parts.join(' &nbsp; ')}` : '';
        });
        hit.addEventListener('mouseleave', () => {
          guide.setAttribute('visibility', 'hidden');
          opts.readoutEl.textContent = 'Hover across the chart to inspect quarterly values.';
        });
        opts.readoutEl.textContent = 'Hover across the chart to inspect quarterly values.';
      }
    }

    const state = {
      startYear: 1980,
      show: { bls: true, corp: true, own: false },
      panel: 'none',
      qaStep: 0,
      qaDone: false,
      choices: Object.assign({}, DEFAULTS)
    };

    const sel = document.getElementById('start-year');
    [1947, 1948, 1950, 1960, 1970, 1975, 1980, 1985, 1990, 1995, 2000, 2005, 2010, 2015, 2020].forEach(y => {
      const opt = document.createElement('option');
      opt.value = String(y); opt.textContent = String(y);
      if (y === 1980) opt.selected = true;
      sel.appendChild(opt);
    });

    function renderChart(animate) {
      const ownRes = computeSeries(state.choices);
      const ownActive = state.show.own;
      const ownLabel = ownRes.freq === 'annual' ? 'Your measure (annual)' : 'Your measure';
      drawChart(document.getElementById('main-chart'), {
        series: [
          { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, show: state.show.bls, muted: ownActive, showAvg: !ownActive },
          { id: 'corp', label: 'BEA nonfin. corporate (net)', color: '#d55e00', pts: SERIES_NFC_NET, show: state.show.corp, muted: ownActive, showAvg: !ownActive },
          { id: 'own', label: ownLabel, color: '#16191d', pts: ownRes.pts, show: ownActive, bold: true, showAvg: ownActive }
        ],
        startYear: state.startYear,
        animate: !!animate,
        readoutEl: document.getElementById('main-readout'),
        yearLiveEl: document.getElementById('chart-year-live')
      });

      const bBls = changeOver(SERIES_BLS, state.startYear);
      const bCorp = changeOver(SERIES_NFC_NET, state.startYear);
      document.getElementById('stat-bls').textContent = `${bBls.last.y.toFixed(1)}%`;
      document.getElementById('delta-bls').textContent = `${fmtSigned(bBls.diff)} since ${bBls.first.label}`;
      document.getElementById('stat-corp').textContent = `${bCorp.last.y.toFixed(1)}%`;
      document.getElementById('delta-corp').textContent = `${fmtSigned(bCorp.diff)} since ${bCorp.first.label}`;
    }

    function renderPanels() {
      const qaBtn = document.getElementById('btn-qa');
      const expBtn = document.getElementById('btn-expert');
      const qaPanel = document.getElementById('qa-panel');
      const expPanel = document.getElementById('expert-panel');
      qaBtn.setAttribute('aria-expanded', String(state.panel === 'qa'));
      expBtn.setAttribute('aria-expanded', String(state.panel === 'expert'));
      qaPanel.hidden = state.panel !== 'qa';
      expPanel.hidden = state.panel !== 'expert';
      if (state.panel === 'qa') renderQA();
      if (state.panel === 'expert') renderExpert();
    }

    function renderQA() {
      const panel = document.getElementById('qa-panel');
      const qs = activeQs(state.choices);
      if (state.qaStep >= qs.length) state.qaStep = qs.length - 1;
      const ownRes = computeSeries(state.choices);
      const ownChg = changeOver(ownRes.pts, state.startYear);
      const periodNote = ownRes.freq === 'annual' ? 'in 2025 (annual)' : 'in 2026 Q3';

      if (state.qaDone) {
        const bBls = changeOver(SERIES_BLS, state.startYear);
        const bCorp = changeOver(SERIES_NFC_NET, state.startYear);
        const listHtml = qs.map(q => {
          const chosen = q.options.find(o => o.v === state.choices[q.id]);
          return `<li><strong>${q.q.split('?')[0]}:</strong> ${chosen ? chosen.label : ''}</li>`;
        }).join('');
        panel.innerHTML = `
          <div class="qa-top">
            <span class="qa-step-label">Walkthrough complete</span>
            <span class="qa-live-stat">Your measure: ${ownChg.last.y.toFixed(1)}% ${periodNote} <span>(${fmtSigned(ownChg.diff)} since ${state.startYear})</span></span>
          </div>
          <div class="qa-summary-grid">
            <div>
              <h2 class="qa-q">Where your definition lands</h2>
              <div class="qa-summary-big">${fmtSigned(ownChg.diff)}</div>
              <p class="qa-debate">Under your choices, labor’s share moved from ${ownChg.first.y.toFixed(1)}% to ${ownChg.last.y.toFixed(1)}%. Over the same span, BLS nonfarm business moved ${fmtSigned(bBls.diff)} and BEA nonfinancial corporate (net) moved ${fmtSigned(bCorp.diff)}.</p>
            </div>
            <div class="qa-procon">
              <div class="qa-procon-head">Your accounting choices</div>
              <ul class="qa-summary-list">${listHtml}</ul>
            </div>
          </div>
          <div class="qa-nav">
            <button type="button" class="btn-ghost" id="qa-edit">Edit answers</button>
            <div class="qa-nav-right">
              <button type="button" class="btn-ghost" id="qa-unfold">Unfold my measure</button>
              <button type="button" class="btn-link" id="qa-to-expert">Switch to quick builder</button>
            </div>
          </div>
        `;
        document.getElementById('qa-edit').onclick = () => { state.qaDone = false; state.qaStep = 0; renderQA(); };
        document.getElementById('qa-unfold').onclick = () => renderChart(true);
        document.getElementById('qa-to-expert').onclick = () => { state.panel = 'expert'; renderPanels(); };
        return;
      }

      const q = qs[state.qaStep];
      const currentOpt = q.options.find(o => o.v === state.choices[q.id]) || q.options[0];
      const baseDiff = ownChg.diff;
      const prog = qs.map((_, i) => `<span class="${i < state.qaStep ? 'done' : i === state.qaStep ? 'now' : ''}"></span>`).join('');
      const optsHtml = q.options.map(o => {
        const testCh = Object.assign({}, state.choices, { [q.id]: o.v });
        const isBlocked = !!blocked(testCh);
        const testPts = computeSeries(testCh).pts;
        const shift = changeOver(testPts, state.startYear).diff - baseDiff;
        const shiftLabel = isBlocked ? 'Unavailable with net'
          : Math.abs(shift) < 0.05 ? 'Selected'
          : (shift > 0 ? '+' : '−') + Math.abs(shift).toFixed(1) + ' pp';
        return `<button type="button" class="qa-opt" data-val="${o.v}" aria-pressed="${state.choices[q.id] === o.v}" ${isBlocked ? 'disabled' : ''}>
          <span><span class="qa-opt-main">${o.label}</span><span class="qa-opt-who">${o.who}</span></span>
          <span class="qa-opt-shift">${shiftLabel}</span>
        </button>`;
      }).join('');

      panel.innerHTML = `
        <div class="qa-top">
          <span class="qa-step-label">Question ${state.qaStep + 1} of ${qs.length}</span>
          <span class="qa-live-stat">Your measure: ${ownChg.last.y.toFixed(1)}% ${periodNote} <span>(${fmtSigned(ownChg.diff)} since ${state.startYear})</span></span>
        </div>
        <div class="qa-progress" aria-hidden="true">${prog}</div>
        <div class="qa-grid">
          <div>
            <h2 class="qa-q">${q.q}</h2>
            <p class="qa-debate">${q.debate}</p>
            <div class="qa-options">${optsHtml}</div>
          </div>
          <div class="qa-procon" aria-live="polite">
            <div class="qa-procon-head">${currentOpt.label}</div>
            <div class="qa-pc-block">
              <span class="qa-pc-label is-pro">The case for</span>
              <p class="qa-pc-text">${currentOpt.pro}</p>
            </div>
            <div class="qa-pc-block">
              <span class="qa-pc-label is-con">The case against</span>
              <p class="qa-pc-text">${currentOpt.con}</p>
            </div>
          </div>
        </div>
        <div class="qa-nav">
          <button type="button" class="btn-ghost" id="qa-prev">${state.qaStep === 0 ? 'Close' : 'Previous question'}</button>
          <div class="qa-nav-right">
            <button type="button" class="btn-link" id="qa-to-expert">Switch to quick builder</button>
            <button type="button" class="btn-primary" id="qa-next">${state.qaStep === qs.length - 1 ? 'See your result' : 'Next question'}</button>
          </div>
        </div>
      `;

      panel.querySelectorAll('.qa-opt').forEach(btn => {
        btn.onclick = () => {
          state.choices[q.id] = btn.dataset.val;
          if (blocked(state.choices)) state.choices.ipp = 'capitalized';
          state.show.own = true;
          document.getElementById('chk-own').checked = true;
          renderChart(false);
          renderQA();
        };
      });
      document.getElementById('qa-prev').onclick = () => {
        if (state.qaStep === 0) { state.panel = 'none'; renderPanels(); }
        else { state.qaStep--; renderQA(); }
      };
      document.getElementById('qa-next').onclick = () => {
        if (state.qaStep === qs.length - 1) state.qaDone = true;
        else state.qaStep++;
        renderQA();
      };
      document.getElementById('qa-to-expert').onclick = () => { state.panel = 'expert'; renderPanels(); };
    }

    function renderExpert() {
      const ownRes = computeSeries(state.choices);
      const ownChg = changeOver(ownRes.pts, state.startYear);
      const periodNote = ownRes.freq === 'annual' ? 'in 2025 (annual)' : 'in 2026 Q3';
      document.getElementById('expert-delta').textContent =
        `Your measure: ${ownChg.last.y.toFixed(1)}% ${periodNote} (${fmtSigned(ownChg.diff)} since ${state.startYear})`;

      const grid = document.getElementById('expert-grid');
      grid.replaceChildren();
      activeQs(state.choices).forEach(q => {
        const grp = document.createElement('div');
        grp.className = 'expert-group';
        const lbl = document.createElement('span');
        lbl.className = 'expert-q'; lbl.textContent = q.q;
        grp.appendChild(lbl);
        const wrap = document.createElement('div');
        wrap.className = 'expert-radios';
        q.options.forEach(o => {
          const b = document.createElement('button');
          b.type = 'button'; b.className = 'expert-radio'; b.textContent = o.label;
          b.setAttribute('aria-pressed', String(state.choices[q.id] === o.v));
          const testCh = Object.assign({}, state.choices, { [q.id]: o.v });
          if (blocked(testCh)) b.disabled = true;
          b.onclick = () => {
            state.choices[q.id] = o.v;
            state.show.own = true;
            document.getElementById('chk-own').checked = true;
            renderChart(false);
            renderExpert();
          };
          wrap.appendChild(b);
        });
        grp.appendChild(wrap);
        grid.appendChild(grp);
      });
    }

    sel.onchange = ev => { state.startYear = Number(ev.target.value); renderChart(true); renderPanels(); };
    ['bls', 'corp', 'own'].forEach(k => {
      document.getElementById('chk-' + k).onchange = ev => { state.show[k] = ev.target.checked; renderChart(false); };
    });
    document.getElementById('btn-replay').onclick = () => renderChart(true);
    document.getElementById('btn-qa').onclick = () => {
      state.panel = state.panel === 'qa' ? 'none' : 'qa';
      if (state.panel === 'qa') {
        state.qaDone = false;
        state.show.own = true;
        document.getElementById('chk-own').checked = true;
        renderChart(false);
      }
      renderPanels();
    };
    document.getElementById('btn-expert').onclick = () => {
      state.panel = state.panel === 'expert' ? 'none' : 'expert';
      if (state.panel === 'expert') {
        state.show.own = true;
        document.getElementById('chk-own').checked = true;
        renderChart(false);
      }
      renderPanels();
    };
    document.getElementById('expert-unfold').onclick = () => renderChart(true);
    document.getElementById('expert-reset').onclick = () => { state.choices = Object.assign({}, DEFAULTS); renderChart(false); renderExpert(); };
    document.getElementById('expert-to-qa').onclick = () => { state.panel = 'qa'; state.qaDone = false; renderPanels(); };

    const vintageEl = document.getElementById('vintage');
    if (vintageEl && META) {
      vintageEl.textContent = `BLS Major Sector Productivity release: ${BLS.release}. BEA NIPA quarterly data through 2026 Q3; annual components run ${META.run_id || ''}.`;
    }

    renderChart(true);
  }

  return { DEFAULTS, CHOICES, blocked, active, compute, change, hp, linear };
});
