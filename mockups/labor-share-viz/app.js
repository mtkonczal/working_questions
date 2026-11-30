(function () {
  'use strict';

  const COMP = window.LS_COMPONENTS;
  const BLS = window.LS_BLS;

  const DEFAULTS = {
    scope: 'total',
    props: 'share',
    taxes: 'split',
    housing: 'in',
    govt: 'in',
    dep: 'gross',
    ipp: 'capitalized',
    income: 'gdp'
  };

  const QUESTIONS = [
    {
      id: 'scope',
      q: 'Whose income are we splitting?',
      why: 'Looking only at corporations avoids guessing how much self-employed owners pay themselves, but leaves out partnerships, sole proprietors, and government.',
      options: [
        { v: 'total', label: 'The whole economy', who: 'Karabarbounis benchmark' },
        { v: 'corporate', label: 'Corporations only', who: 'BEA corporate value added' },
        { v: 'nonfin', label: 'Nonfinancial corporations', who: 'Excludes banks and insurers' }
      ]
    },
    {
      id: 'props',
      q: 'A self-employed plumber owns her van. How much of her income is pay?',
      why: 'Proprietors’ income mixes wages and business profit. Different methods split it differently.',
      totalOnly: true,
      options: [
        { v: 'share', label: 'Same split as everyone else', who: 'Karabarbounis' },
        { v: 'wage', label: 'Same wage as payroll workers', who: 'BLS method' },
        { v: 'most', label: 'Three-quarters is pay', who: 'Smith, Yagan, Zidar & Zwick' },
        { v: 'half', label: 'Half is pay', who: 'Rule of thumb' },
        { v: 'capital', label: 'None: count it all as profit', who: 'Lower bound' }
      ]
    },
    {
      id: 'housing',
      q: 'Homeowners effectively rent their houses to themselves. Count it?',
      why: 'BEA imputes rent for owner-occupied homes and counts it as capital income. Rising home values push housing’s share up.',
      totalOnly: true,
      options: [
        { v: 'in', label: 'Yes, include housing', who: 'Karabarbounis' },
        { v: 'out', label: 'No, exclude housing', who: 'Rognlie (2015)' }
      ]
    },
    {
      id: 'dep',
      q: 'Machines and buildings wear out. Count depreciation as income?',
      why: 'Gross measures include capital replacement; net measures subtract depreciation first, raising labor’s share.',
      options: [
        { v: 'gross', label: 'Gross (keep depreciation in)', who: 'Karabarbounis' },
        { v: 'net', label: 'Net (subtract depreciation)', who: 'Piketty; Rognlie' }
      ]
    },
    {
      id: 'ipp',
      q: 'Is software and R&D an investment or a business cost?',
      why: 'Since 1999, BEA counts R&D and software as capital investment rather than an intermediate expense, which expands the denominator.',
      totalOnly: true,
      options: [
        { v: 'capitalized', label: 'Investment (BEA rules since 1999)', who: 'BEA; Karabarbounis' },
        { v: 'expensed', label: 'A cost (pre-1999 accounting)', who: 'Koh, Santaeulàlia-Llopis & Zheng' }
      ]
    },
    {
      id: 'taxes',
      q: 'Sales and property taxes come off the top. Who bears them?',
      why: 'Taxes on production sit between what buyers pay and what workers and owners divide.',
      options: [
        { v: 'split', label: 'Split proportionally', who: 'Karabarbounis' },
        { v: 'capital', label: 'Leave in denominator (capital side)', who: 'Plain GDP denominator' }
      ]
    },
    {
      id: 'govt',
      q: 'Government makes no profit. Keep it in the economy-wide measure?',
      why: 'Government value added is mostly payroll plus depreciation, so removing it focuses on the private business sector.',
      totalOnly: true,
      options: [
        { v: 'in', label: 'Keep government in', who: 'Karabarbounis' },
        { v: 'out', label: 'Private economy only', who: 'Private production view' }
      ]
    },
    {
      id: 'income',
      q: 'Measure total output by spending (GDP) or by incomes earned (GDI)?',
      why: 'In theory GDP equals GDI; in practice the statistical discrepancy shifts the ratio slightly.',
      totalOnly: true,
      options: [
        { v: 'gdp', label: 'Spending side (GDP)', who: 'Karabarbounis' },
        { v: 'gdi', label: 'Income side (GDI)', who: 'Income-side accounts' }
      ]
    }
  ];

  function computeMeasure(choices) {
    const ch = Object.assign({}, DEFAULTS, choices || {});
    if (ch.scope === 'total' && ch.dep === 'net' && ch.ipp === 'expensed') {
      ch.ipp = 'capitalized';
    }
    const S = COMP.series;
    const years = COMP.years;
    const pts = [];
    for (let i = 0; i < years.length; i++) {
      const v = k => {
        const x = S[k][i];
        return x === null || x === undefined ? NaN : x;
      };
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
        let WS = v('ws_nonag') + v('ws_ag');
        const SE = v('se_nonag') + v('se_ag');
        if (ch.housing === 'out') {
          Y -= v('h_gva'); CE -= v('h_comp'); Tx -= v('h_tax') - v('h_sub'); PI -= v('h_prop'); CFC -= v('h_cfc');
        }
        if (ch.govt === 'out') {
          Y -= v('g_gva'); CE -= v('g_comp'); CFC -= v('g_gva') - v('g_comp'); WS -= v('ws_gov');
        }
        if (ch.ipp === 'expensed') Y -= v('ipp_priv');
        if (ch.dep === 'net') Y -= CFC;
        const D = ch.taxes === 'split' ? Y - Tx : Y;
        r = ch.props === 'share' ? CE / (D - PI)
          : ch.props === 'wage' ? CE * (1 + SE / WS) / D
          : ch.props === 'capital' ? CE / D
          : ch.props === 'half' ? (CE + 0.5 * PI) / D
          : ch.props === 'most' ? (CE + 0.75 * PI) / D
          : (CE + PI) / D;
      }
      if (Number.isFinite(r)) pts.push({ x: years[i], y: r * 100 });
    }
    return pts;
  }

  function blsQuarterlyPoints() {
    return BLS.quarterly.map(d => ({ x: d[0] + (d[1] - 1) * 0.25, y: d[2], label: d[0] + ' Q' + d[1] }));
  }

  const SERIES_BLS = blsQuarterlyPoints();
  const SERIES_CORP = computeMeasure({ scope: 'corporate' });
  const SERIES_KARAB = computeMeasure(DEFAULTS);
  const SERIES_ROGNLIE = computeMeasure({ housing: 'out', dep: 'net' });
  const SERIES_KOH = computeMeasure({ ipp: 'expensed' });

  function changeOver(pts, startYear) {
    const filtered = pts.filter(p => p.x >= startYear);
    if (filtered.length < 2) return null;
    const first = filtered[0];
    const last = filtered[filtered.length - 1];
    return { first, last, diff: last.y - first.y };
  }

  function fmtSigned(n) {
    return (n >= 0 ? '+' : '−') + Math.abs(n).toFixed(1) + ' pp';
  }

  function activeQuestions(ch) {
    return QUESTIONS.filter(q => !(q.totalOnly && ch.scope !== 'total'));
  }

  /* =========================================================
     Shared SVG Line Chart Renderer
     ========================================================= */
  function drawChart(svgEl, opts) {
    const W = 740, H = 370;
    const pad = { top: 22, right: 162, bottom: 34, left: 42 };
    const startYear = opts.startYear || 1980;
    const endYear = 2026.75;

    const visible = opts.series.filter(s => s.show !== false);
    const allPts = [];
    visible.forEach(s => {
      s.pts.forEach(p => { if (p.x >= startYear) allPts.push(p.y); });
    });

    let yMin = Math.floor((Math.min(...allPts) - 2.5) / 5) * 5;
    let yMax = Math.ceil((Math.max(...allPts) + 2.5) / 5) * 5;
    if (yMax - yMin < 15) { yMin -= 2; yMax += 3; }

    const sx = x => pad.left + ((x - startYear) / (endYear - startYear)) * (W - pad.left - pad.right);
    const sy = y => pad.top + ((yMax - y) / (yMax - yMin)) * (H - pad.top - pad.bottom);

    const NS = 'http://www.w3.org/2000/svg';
    const el = (tag, attrs, text) => {
      const n = document.createElementNS(NS, tag);
      if (attrs) Object.keys(attrs).forEach(k => n.setAttribute(k, attrs[k]));
      if (text !== undefined) n.textContent = text;
      return n;
    };

    svgEl.setAttribute('viewBox', `0 0 ${W} ${H}`);
    svgEl.replaceChildren();

    // Optional shaded post-2000 zone
    if (opts.shadePost2000 && startYear < 2000) {
      const x2000 = sx(2000);
      svgEl.appendChild(el('rect', {
        x: x2000, y: pad.top, width: W - pad.right - x2000, height: H - pad.top - pad.bottom,
        fill: '#f2f6f6'
      }));
      svgEl.appendChild(el('text', {
        x: x2000 + 8, y: pad.top + 15, fill: '#4e5c5e', 'font-size': 11.5, 'font-family': 'Jost, Arial, sans-serif'
      }, 'Post-2000 break'));
    }

    // Horizontal gridlines
    const step = (yMax - yMin) > 30 ? 10 : 5;
    for (let y = Math.ceil(yMin / step) * step; y <= yMax; y += step) {
      const py = sy(y);
      svgEl.appendChild(el('line', {
        x1: pad.left, y1: py, x2: W - pad.right, y2: py,
        stroke: '#e6eeee', 'stroke-width': 1
      }));
      svgEl.appendChild(el('text', {
        x: pad.left - 8, y: py + 4, 'text-anchor': 'end',
        fill: '#4e5c5e', 'font-size': 12, 'font-family': 'Jost, Arial, sans-serif'
      }, y + '%'));
    }

    // X ticks
    const xTicks = startYear <= 1950 ? [1950, 1960, 1970, 1980, 1990, 2000, 2010, 2020] : [1980, 1990, 2000, 2010, 2020];
    xTicks.forEach(yr => {
      const px = sx(yr);
      svgEl.appendChild(el('line', {
        x1: px, y1: H - pad.bottom, x2: px, y2: H - pad.bottom + 5,
        stroke: '#4e5c5e', 'stroke-width': 1
      }));
      svgEl.appendChild(el('text', {
        x: px, y: H - pad.bottom + 20, 'text-anchor': 'middle',
        fill: '#4e5c5e', 'font-size': 12, 'font-family': 'Jost, Arial, sans-serif'
      }, String(yr)));
    });
    svgEl.appendChild(el('line', {
      x1: pad.left, y1: H - pad.bottom, x2: W - pad.right, y2: H - pad.bottom,
      stroke: '#16191d', 'stroke-width': 1.2
    }));

    // Draw lines + collect end labels for collision nudging
    const labels = [];
    const animatedPaths = [];

    visible.forEach(s => {
      const pts = s.pts.filter(p => p.x >= startYear);
      if (!pts.length) return;
      const d = pts.map((p, i) => (i ? 'L' : 'M') + sx(p.x).toFixed(1) + ',' + sy(p.y).toFixed(1)).join(' ');
      const path = el('path', {
        d,
        fill: 'none',
        stroke: s.color,
        'stroke-width': s.width || (s.muted ? 1.8 : 2.8),
        'stroke-opacity': s.muted ? 0.35 : 1,
        'stroke-dasharray': s.dashed ? '6 4' : 'none',
        'stroke-linejoin': 'round',
        'stroke-linecap': 'round'
      });
      svgEl.appendChild(path);
      if (opts.animate && !s.dashed) {
        const len = path.getTotalLength();
        path.style.strokeDasharray = len;
        path.style.strokeDashoffset = len;
        path.classList.add('draw-line');
        animatedPaths.push({ path, delay: s.delay || 0 });
      }

      const last = pts[pts.length - 1];
      const endDot = el('circle', {
        cx: sx(last.x), cy: sy(last.y), r: s.muted ? 2.5 : 4,
        fill: s.color, 'fill-opacity': s.muted ? 0.45 : 1,
        opacity: opts.animate ? 0 : 1
      });
      if (opts.animate) endDot.classList.add('fade-end');
      svgEl.appendChild(endDot);
      labels.push({
        y: sy(last.y),
        x: W - pad.right + 10,
        name: s.label,
        val: last.y.toFixed(1) + '%',
        color: s.color,
        muted: !!s.muted,
        delay: s.delay || 0,
        endDot
      });
    });

    // Collision resolution for right-side direct labels (34px clearance for 2-line blocks)
    labels.sort((a, b) => a.y - b.y);
    const minGap = 34;
    for (let i = 1; i < labels.length; i++) {
      if (labels[i].y - labels[i - 1].y < minGap) {
        labels[i].y = labels[i - 1].y + minGap;
      }
    }
    const maxLabelY = H - pad.bottom - 14;
    if (labels.length && labels[labels.length - 1].y > maxLabelY) {
      labels[labels.length - 1].y = maxLabelY;
      for (let i = labels.length - 2; i >= 0; i--) {
        if (labels[i + 1].y - labels[i].y < minGap) {
          labels[i].y = labels[i + 1].y - minGap;
        }
      }
    }
    labels.forEach(lb => {
      const g = el('g', { opacity: opts.animate ? 0 : (lb.muted ? 0.55 : 1) });
      if (opts.animate) g.classList.add('fade-end');
      g.appendChild(el('text', {
        x: lb.x, y: lb.y - 1, fill: lb.color,
        'font-size': 12.5, 'font-weight': 600, 'font-family': 'Jost, Arial, sans-serif'
      }, lb.name));
      g.appendChild(el('text', {
        x: lb.x, y: lb.y + 13, fill: '#4e5c5e',
        'font-size': 12, 'font-family': 'Jost, Arial, sans-serif'
      }, lb.val));
      svgEl.appendChild(g);
      lb.labelGroup = g;
    });

    // Trigger draw animation
    if (opts.animate && animatedPaths.length) {
      const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      animatedPaths.forEach(({ path, delay }) => {
        if (reduced) {
          path.style.strokeDashoffset = 0;
        } else {
          setTimeout(() => { path.style.strokeDashoffset = 0; }, 40 + delay);
        }
      });
      labels.forEach(lb => {
        const showEnd = () => {
          lb.endDot.setAttribute('opacity', '1');
          lb.labelGroup.setAttribute('opacity', lb.muted ? '0.55' : '1');
        };
        if (reduced) showEnd();
        else setTimeout(showEnd, 1150 + lb.delay);
      });
    }

    // Hover crosshair & readout
    if (opts.readoutEl) {
      const guide = el('line', {
        x1: 0, y1: pad.top, x2: 0, y2: H - pad.bottom,
        stroke: '#16191d', 'stroke-width': 1, 'stroke-dasharray': '3 3', visibility: 'hidden'
      });
      svgEl.appendChild(guide);
      const hit = el('rect', {
        x: pad.left, y: pad.top, width: W - pad.left - pad.right, height: H - pad.top - pad.bottom,
        fill: 'transparent', style: 'cursor:crosshair'
      });
      svgEl.appendChild(hit);

      hit.addEventListener('mousemove', ev => {
        const rect = svgEl.getBoundingClientRect();
        const mx = ((ev.clientX - rect.left) / rect.width) * W;
        const yr = Math.round(startYear + ((mx - pad.left) / (W - pad.left - pad.right)) * (endYear - startYear));
        const clamped = Math.max(startYear, Math.min(2026, yr));
        const px = sx(clamped);
        guide.setAttribute('x1', px);
        guide.setAttribute('x2', px);
        guide.setAttribute('visibility', 'visible');
        const parts = [];
        visible.forEach(s => {
          const near = s.pts.find(p => Math.floor(p.x) === clamped);
          if (near) parts.push(`${s.label}: <strong>${near.y.toFixed(1)}%</strong>`);
        });
        opts.readoutEl.innerHTML = parts.length
          ? `<strong>${clamped}</strong> &nbsp; ${parts.join(' &nbsp; ')}`
          : '';
      });
      hit.addEventListener('mouseleave', () => {
        guide.setAttribute('visibility', 'hidden');
        opts.readoutEl.textContent = opts.defaultReadout || 'Hover across the chart to inspect annual values.';
      });
      opts.readoutEl.textContent = opts.defaultReadout || 'Hover across the chart to inspect annual values.';
    }
  }

  /* =========================================================
     DESIGN 1: Three Benchmarks + Guided Q&A Adventure
     ========================================================= */
  const d1 = {
    startYear: 1980,
    focus: null, // null | 'bls' | 'corp' | 'karab'
    mode: 'intro', // 'intro' | 'qa' | 'done'
    step: 0,
    choices: Object.assign({}, DEFAULTS)
  };

  function renderD1() {
    const svg = document.getElementById('d1-chart');
    const readout = document.getElementById('d1-readout');
    const customPts = computeMeasure(d1.choices);
    const inBuilder = d1.mode === 'qa' || d1.mode === 'done';

    const series = [
      { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, muted: inBuilder || (d1.focus && d1.focus !== 'bls') },
      { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP, muted: inBuilder || (d1.focus && d1.focus !== 'corp') },
      { id: 'karab', label: 'Whole economy', color: '#e0a81e', pts: SERIES_KARAB, muted: inBuilder || (d1.focus && d1.focus !== 'karab') }
    ];
    if (inBuilder) {
      series.push({ id: 'own', label: 'Your measure', color: '#2f7eb2', pts: customPts, width: 3.2 });
    }

    drawChart(svg, { series, startYear: d1.startYear, readoutEl: readout });

    // Benchmark strip
    const bBls = changeOver(SERIES_BLS, d1.startYear);
    const bCorp = changeOver(SERIES_CORP, d1.startYear);
    const bKar = changeOver(SERIES_KARAB, d1.startYear);
    document.getElementById('d1-bls-val').textContent = bBls.last.y.toFixed(1) + '%';
    document.getElementById('d1-bls-delta').textContent = `${fmtSigned(bBls.diff)} since ${d1.startYear} (through 2026 Q3)`;
    document.getElementById('d1-corp-val').textContent = bCorp.last.y.toFixed(1) + '%';
    document.getElementById('d1-corp-delta').textContent = `${fmtSigned(bCorp.diff)} since ${d1.startYear} (through 2025)`;
    document.getElementById('d1-karab-val').textContent = bKar.last.y.toFixed(1) + '%';
    document.getElementById('d1-karab-delta').textContent = `${fmtSigned(bKar.diff)} since ${d1.startYear} (through 2025)`;

    document.querySelectorAll('#panel-1 .bench-btn').forEach(btn => {
      const id = btn.dataset.bench;
      btn.classList.toggle('is-dim', !!(d1.focus && d1.focus !== id));
    });

    // Q&A Box
    const box = document.getElementById('d1-qa');
    const qs = activeQuestions(d1.choices);
    if (d1.step >= qs.length) d1.step = qs.length - 1;

    if (d1.mode === 'intro') {
      box.innerHTML = `
        <div class="qa-head"><h2>Design your own measure</h2></div>
        <p class="qa-intro">Every labor share number rests on accounting calls: how to split self-employed income, whether to count housing or depreciation, and how to treat software and R&amp;D.</p>
        <p class="qa-intro">Walk through ${qs.length} short questions to build your own definition and watch it move against the three benchmarks.</p>
        <button type="button" class="qa-start-btn" id="d1-start">Start the walkthrough</button>
      `;
      document.getElementById('d1-start').onclick = () => { d1.mode = 'qa'; d1.step = 0; renderD1(); };
    } else if (d1.mode === 'qa') {
      const q = qs[d1.step];
      const baseChange = changeOver(customPts, d1.startYear).diff;
      const prog = qs.map((_, i) => `<span class="${i < d1.step ? 'done' : i === d1.step ? 'now' : ''}"></span>`).join('');
      const optsHtml = q.options.map(o => {
        const testCh = Object.assign({}, d1.choices, { [q.id]: o.v });
        const blocked = testCh.scope === 'total' && testCh.dep === 'net' && testCh.ipp === 'expensed';
        const testPts = computeMeasure(testCh);
        const shift = changeOver(testPts, d1.startYear).diff - baseChange;
        const shiftLabel = blocked ? 'Unavailable with net'
          : Math.abs(shift) < 0.05 ? 'Current'
          : (shift > 0 ? '+' : '−') + Math.abs(shift).toFixed(1) + ' pp';
        const selected = d1.choices[q.id] === o.v;
        return `<button type="button" class="qa-opt" data-val="${o.v}" aria-pressed="${selected}" ${blocked ? 'disabled' : ''}>
          <span><span class="qa-opt-main">${o.label}</span><span class="qa-opt-who">${o.who}</span></span>
          <span class="qa-opt-shift">${shiftLabel}</span>
        </button>`;
      }).join('');

      box.innerHTML = `
        <div class="qa-head">
          <h2>Design your own</h2>
          <span class="qa-step-count">Question ${d1.step + 1} of ${qs.length}</span>
        </div>
        <div class="qa-progress" aria-hidden="true">${prog}</div>
        <p class="qa-q">${q.q}</p>
        <p class="qa-why">${q.why}</p>
        <div class="qa-options">${optsHtml}</div>
        <div class="qa-nav">
          <button type="button" class="qa-secondary" id="d1-prev">${d1.step === 0 ? 'Exit' : 'Back'}</button>
          <button type="button" class="qa-primary" id="d1-next">${d1.step === qs.length - 1 ? 'See your result' : 'Next question'}</button>
        </div>
      `;
      box.querySelectorAll('.qa-opt').forEach(btn => {
        btn.onclick = () => {
          d1.choices[q.id] = btn.dataset.val;
          if (d1.choices.scope === 'total' && d1.choices.dep === 'net' && d1.choices.ipp === 'expensed') {
            d1.choices.ipp = 'capitalized';
          }
          renderD1();
        };
      });
      document.getElementById('d1-prev').onclick = () => {
        if (d1.step === 0) d1.mode = 'intro';
        else d1.step--;
        renderD1();
      };
      document.getElementById('d1-next').onclick = () => {
        if (d1.step === qs.length - 1) d1.mode = 'done';
        else d1.step++;
        renderD1();
      };
    } else {
      const own = changeOver(customPts, d1.startYear);
      const kar = changeOver(SERIES_KARAB, d1.startYear);
      const gap = own.diff - kar.diff;
      const summaryItems = qs.map(q => {
        const chosen = q.options.find(o => o.v === d1.choices[q.id]);
        return `<li><strong>${q.q.split('?')[0]}:</strong> ${chosen ? chosen.label : ''}</li>`;
      }).join('');
      box.innerHTML = `
        <div class="qa-head"><h2>Your labor share</h2></div>
        <div class="qa-summary-val">${own.last.y.toFixed(1)}% in 2025</div>
        <p class="qa-why">Changed by <strong>${fmtSigned(own.diff)}</strong> since ${d1.startYear} (${Math.abs(gap) < 0.05 ? 'matching' : (gap > 0 ? fmtSigned(gap) + ' less decline than' : fmtSigned(gap) + ' steeper than')} Karabarbounis’s benchmark).</p>
        <ul class="qa-summary-list">${summaryItems}</ul>
        <div class="qa-nav">
          <button type="button" class="qa-secondary" id="d1-edit">Edit answers</button>
          <button type="button" class="qa-secondary" id="d1-reset">Reset to benchmarks</button>
        </div>
      `;
      document.getElementById('d1-edit').onclick = () => { d1.mode = 'qa'; d1.step = 0; renderD1(); };
      document.getElementById('d1-reset').onclick = () => { d1.choices = Object.assign({}, DEFAULTS); d1.mode = 'intro'; renderD1(); };
    }
  }

  /* =========================================================
     DESIGN 2: Animated Unfold + Collapsible Dropdown
     ========================================================= */
  const d2 = {
    startYear: 1980,
    show: { bls: true, corp: true, karab: true, own: false },
    choices: Object.assign({}, DEFAULTS)
  };

  function renderD2(animate) {
    const svg = document.getElementById('d2-chart');
    const readout = document.getElementById('d2-readout');
    const customPts = computeMeasure(d2.choices);

    const series = [
      { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, show: d2.show.bls, delay: 0 },
      { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP, show: d2.show.corp, delay: 220 },
      { id: 'karab', label: 'Whole economy', color: '#e0a81e', pts: SERIES_KARAB, show: d2.show.karab, delay: 440 },
      { id: 'own', label: 'Your measure', color: '#2f7eb2', pts: customPts, show: d2.show.own, width: 3.1, delay: 0 }
    ];
    drawChart(svg, { series, startYear: d2.startYear, animate: !!animate, readoutEl: readout });

    const own = changeOver(customPts, d2.startYear);
    const kar = changeOver(SERIES_KARAB, d2.startYear);
    const delta = own.diff - kar.diff;
    document.getElementById('d2-delta').textContent =
      `Your measure: ${own.last.y.toFixed(1)}% in 2025 (${fmtSigned(own.diff)} since ${d2.startYear}, ${Math.abs(delta) < 0.05 ? 'same as' : fmtSigned(delta) + ' vs.'} Karabarbounis)`;

    // Build radio controls inside dropdown
    const grid = document.getElementById('d2-grid');
    grid.replaceChildren();
    activeQuestions(d2.choices).forEach(q => {
      const grp = document.createElement('div');
      grp.className = 'd2-q-group';
      const lbl = document.createElement('span');
      lbl.className = 'd2-q-label';
      lbl.textContent = q.q;
      grp.appendChild(lbl);
      const wrap = document.createElement('div');
      wrap.className = 'd2-radios';
      q.options.forEach(o => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'd2-radio';
        b.textContent = o.label;
        b.setAttribute('aria-pressed', String(d2.choices[q.id] === o.v));
        const blocked = d2.choices.scope === 'total' && (
          (q.id === 'dep' && o.v === 'net' && d2.choices.ipp === 'expensed') ||
          (q.id === 'ipp' && o.v === 'expensed' && d2.choices.dep === 'net')
        );
        if (blocked) b.disabled = true;
        b.onclick = () => {
          d2.choices[q.id] = o.v;
          d2.show.own = true;
          document.getElementById('d2-chk-own').checked = true;
          renderD2(false);
        };
        wrap.appendChild(b);
      });
      grp.appendChild(wrap);
      grid.appendChild(grp);
    });
  }

  // Homepage animated card preview inside Design 2
  function renderHomepagePreview(animate) {
    const svg = document.getElementById('home-preview-svg');
    const series = [
      { id: 'bls', label: 'BLS nonfarm', color: '#0f5c66', pts: SERIES_BLS, delay: 0 },
      { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP, delay: 250 },
      { id: 'karab', label: 'Whole economy', color: '#e0a81e', pts: SERIES_KARAB, delay: 500 }
    ];
    drawChart(svg, { series, startYear: 1980, animate: !!animate });
  }

  /* =========================================================
     DESIGN 3: 3-Chapter Narrative Walkthrough + Adventure
     ========================================================= */
  const d3 = {
    startYear: 1980,
    step: 0, // 0=BLS, 1=+Corp, 2=+Karab/Debate, 3=Build your own
    preset: 'karab', // 'karab' | 'rognlie' | 'koh'
    qaStep: 0,
    choices: Object.assign({}, DEFAULTS)
  };

  function renderD3(animate) {
    const svg = document.getElementById('d3-chart');
    const readout = document.getElementById('d3-readout');
    let series = [];

    if (d3.step === 0) {
      series = [{ id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS }];
    } else if (d3.step === 1) {
      series = [
        { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, muted: true },
        { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP }
      ];
    } else if (d3.step === 2) {
      const third = d3.preset === 'rognlie'
        ? { id: 'rog', label: 'Ex-housing & net', color: '#2f7eb2', pts: SERIES_ROGNLIE }
        : d3.preset === 'koh'
        ? { id: 'koh', label: 'R&D as a cost', color: '#7c4d8b', pts: SERIES_KOH }
        : { id: 'karab', label: 'Karabarbounis', color: '#e0a81e', pts: SERIES_KARAB };
      series = [
        { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, muted: true },
        { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP, muted: true },
        third
      ];
    } else {
      series = [
        { id: 'bls', label: 'BLS nonfarm business', color: '#0f5c66', pts: SERIES_BLS, muted: true },
        { id: 'karab', label: 'Karabarbounis', color: '#e0a81e', pts: SERIES_KARAB, muted: true },
        { id: 'own', label: 'Your measure', color: '#2f7eb2', pts: computeMeasure(d3.choices), width: 3.2 }
      ];
    }

    drawChart(svg, {
      series,
      startYear: d3.startYear,
      shadePost2000: d3.step === 0,
      animate: !!animate,
      readoutEl: readout
    });

    document.querySelectorAll('#panel-3 .d3-step').forEach((el, i) => {
      if (i === d3.step) el.setAttribute('aria-current', 'step');
      else el.removeAttribute('aria-current');
    });
    document.querySelectorAll('#panel-3 .d3-preset').forEach(b => {
      b.setAttribute('aria-pressed', String(b.dataset.preset === d3.preset));
    });

    const embed = document.getElementById('d3-qa-embed');
    embed.hidden = d3.step !== 3;
    if (d3.step === 3) {
      const qs = activeQuestions(d3.choices);
      if (d3.qaStep >= qs.length) d3.qaStep = qs.length - 1;
      const q = qs[d3.qaStep];
      const own = changeOver(computeMeasure(d3.choices), d3.startYear);
      embed.innerHTML = `
        <div class="qa-head">
          <span class="qa-step-count">Question ${d3.qaStep + 1} of ${qs.length}</span>
          <span class="qa-step-count">${own.last.y.toFixed(1)}% (${fmtSigned(own.diff)})</span>
        </div>
        <p class="qa-q" style="font-size:16.5px">${q.q}</p>
        <div class="qa-options">
          ${q.options.map(o => `<button type="button" class="qa-opt" data-val="${o.v}" aria-pressed="${d3.choices[q.id] === o.v}"><span class="qa-opt-main">${o.label}</span></button>`).join('')}
        </div>
        <div class="qa-nav">
          <button type="button" class="qa-secondary" id="d3-prev" ${d3.qaStep === 0 ? 'disabled' : ''}>Back</button>
          <button type="button" class="qa-secondary" id="d3-next">${d3.qaStep === qs.length - 1 ? 'Start over' : 'Next'}</button>
        </div>
      `;
      embed.querySelectorAll('.qa-opt').forEach(b => {
        b.onclick = () => {
          d3.choices[q.id] = b.dataset.val;
          if (d3.choices.scope === 'total' && d3.choices.dep === 'net' && d3.choices.ipp === 'expensed') d3.choices.ipp = 'capitalized';
          renderD3(false);
        };
      });
      document.getElementById('d3-prev').onclick = () => { if (d3.qaStep > 0) { d3.qaStep--; renderD3(false); } };
      document.getElementById('d3-next').onclick = () => { d3.qaStep = (d3.qaStep + 1) % qs.length; renderD3(false); };
    }
  }

  /* =========================================================
     Wire up navigation & controls
     ========================================================= */
  function showPanel(num) {
    [1, 2, 3].forEach(n => {
      document.getElementById('panel-' + n).hidden = n !== num;
      document.querySelector(`.mock-tab[data-panel="${n}"]`).setAttribute('aria-selected', String(n === num));
    });
    if (num === 1) renderD1();
    if (num === 2) { renderD2(true); renderHomepagePreview(true); }
    if (num === 3) renderD3(true);
  }

  document.querySelectorAll('.mock-tab').forEach(tab => {
    tab.onclick = () => showPanel(Number(tab.dataset.panel));
  });

  // Design 1 controls
  document.querySelectorAll('#panel-1 .window-toggle button').forEach(b => {
    b.onclick = () => {
      d1.startYear = Number(b.dataset.start);
      document.querySelectorAll('#panel-1 .window-toggle button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
      renderD1();
    };
  });
  document.querySelectorAll('#panel-1 .bench-btn').forEach(b => {
    b.onclick = () => {
      d1.focus = d1.focus === b.dataset.bench ? null : b.dataset.bench;
      renderD1();
    };
  });

  // Design 2 controls
  document.querySelectorAll('#panel-2 .window-toggle button').forEach(b => {
    b.onclick = () => {
      d2.startYear = Number(b.dataset.start);
      document.querySelectorAll('#panel-2 .window-toggle button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
      renderD2(false);
    };
  });
  ['bls', 'corp', 'karab', 'own'].forEach(k => {
    document.getElementById('d2-chk-' + k).onchange = ev => {
      d2.show[k] = ev.target.checked;
      renderD2(false);
    };
  });
  document.getElementById('d2-replay').onclick = () => renderD2(true);
  document.getElementById('home-replay').onclick = () => renderHomepagePreview(true);
  document.getElementById('d2-dropdown').addEventListener('toggle', ev => {
    if (ev.target.open && !d2.show.own) {
      d2.show.own = true;
      document.getElementById('d2-chk-own').checked = true;
      renderD2(false);
    }
  });

  // Design 3 controls
  document.querySelectorAll('#panel-3 .window-toggle button').forEach(b => {
    b.onclick = () => {
      d3.startYear = Number(b.dataset.start);
      document.querySelectorAll('#panel-3 .window-toggle button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
      renderD3(false);
    };
  });
  document.querySelectorAll('#panel-3 .d3-step').forEach((s, idx) => {
    s.onclick = ev => {
      if (ev.target.closest('.d3-preset')) return;
      d3.step = idx;
      renderD3(idx < 2);
    };
  });
  document.querySelectorAll('#panel-3 .d3-preset').forEach(b => {
    b.onclick = ev => {
      ev.stopPropagation();
      d3.step = 2;
      d3.preset = b.dataset.preset;
      renderD3(false);
    };
  });

  // Initial render
  renderD1();
})();
