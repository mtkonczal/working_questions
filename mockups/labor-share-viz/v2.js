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

  // Plain-English questions, leading debate context, and per-option Pro/Con (grounded in args.js & Karabarbounis 2024)
  const QUESTIONS = [
    {
      id: 'scope',
      q: 'Whose income are we splitting?',
      debate: 'Economists start with a basic choice: measure the entire economy, or focus only on corporations. Looking at corporations avoids messy guesses about self-employed owners and home equity, but it leaves out roughly two-fifths of GDP.',
      options: [
        {
          v: 'total',
          label: 'The whole economy',
          who: 'Karabarbounis benchmark',
          pro: 'Counts everyone who works, so it answers the economy-wide distribution question directly.',
          con: 'Forces you to make judgment calls on the next seven questions: self-employed pay, housing, and government.'
        },
        {
          v: 'corporate',
          label: 'Corporations only',
          who: 'BEA corporate value added',
          pro: 'No self-employed income to split and no imputed rent for homeowners. Every dollar is cleanly recorded as payroll or corporate return.',
          con: 'Covers only half to three-fifths of GDP, and the corporate slice grew over time, so shifts in business form can move the line.'
        },
        {
          v: 'nonfin',
          label: 'Nonfinancial corporations only',
          who: 'Common in macro research',
          pro: 'Drops banks and insurers, whose output is mostly interest margins and fees that are notoriously hard to measure.',
          con: 'Covers an even smaller slice of the economy and leaves out a sector where a lot of very high pay goes.'
        }
      ]
    },
    {
      id: 'props',
      q: 'A self-employed plumber owns her van. How much of her income is pay?',
      debate: 'Proprietors’ income blends a business owner’s labor with the return on their tools, land, or brand. How you split it is one of the oldest fights in labor-share data: counting more of it as pay raises labor’s share today, but raises the 1940s and 1950s even more, when family farms and small shops were far more common.',
      totalOnly: true,
      options: [
        {
          v: 'share',
          label: 'Same split as everyone else',
          who: 'Karabarbounis preferred',
          pro: 'Assumes self-employed businesses split income between labor and capital just like the rest of the economy, so nobody has to guess a wage.',
          con: 'Because proprietors drop out of the ratio, the long-run decline of family farms and independent shops cannot move the line.'
        },
        {
          v: 'wage',
          label: 'Same wage as payroll workers',
          who: 'BLS method',
          pro: 'Credits each self-employed worker with the average wage of a payroll employee—the standard approach behind the headline BLS series.',
          con: 'Values 1948 farm hours at factory wages, which pushes early labor share very high and makes the postwar fall look steepest.'
        },
        {
          v: 'most',
          label: 'Three-quarters is pay',
          who: 'Smith, Yagan, Zidar & Zwick (2019)',
          pro: 'Tax-return research finds about three-quarters of pass-through business profit reflects the owner’s own work and skill, not passive capital.',
          con: 'That estimate comes from modern high-earning pass-through owners (doctors, lawyers, consultants), not 1948 farmers.'
        },
        {
          v: 'half',
          label: 'Half is pay, half is profit',
          who: 'Rule of thumb',
          pro: 'A transparent middle ground that avoids extreme assumptions in either direction.',
          con: 'Arbitrary: the true split is very different for a family farm than for a solo consulting practice.'
        },
        {
          v: 'capital',
          label: 'None: count it all as profit',
          who: 'Lower bound',
          pro: 'The strictest accounting rule: only formal paychecks and benefits count as labor income.',
          con: 'A plumber’s income is mostly her labor, not her van. Counting none of it as pay understates labor’s share, especially in the 1940s.'
        },
        {
          v: 'labor',
          label: 'All of it: count it all as pay',
          who: 'Upper bound',
          pro: 'Treats self-employment as work, which most of it is.',
          con: 'Ignores the van, the farm, and the shop entirely, treating all business capital of sole proprietors as wages.'
        }
      ]
    },
    {
      id: 'housing',
      q: 'Homeowners effectively rent their houses to themselves. Count it?',
      debate: 'National accounts count the rent homeowners would pay themselves as capital income. Matthew Rognlie (2015) argued that rising housing values—not corporate profits—drove most of the long-run rise in capital’s share. Critics counter that housing is real wealth earning a real return.',
      totalOnly: true,
      options: [
        {
          v: 'in',
          label: 'Yes, include housing',
          who: 'Karabarbounis',
          pro: 'A house is capital earning a return, and owning a home is owning capital. Rising home equity is part of how capital’s slice grew.',
          con: 'Most of it is imputed rent that no one actually writes a check for, making it sensitive to how BEA estimates rent.'
        },
        {
          v: 'out',
          label: 'No, exclude housing',
          who: 'Rognlie (2015)',
          pro: 'Strips out home prices and land scarcity so you can see what is actually happening inside the business economy.',
          con: 'Leaves out a huge share of household wealth and real housing costs that families face.'
        }
      ]
    },
    {
      id: 'dep',
      q: 'Machines and software wear out. Count depreciation as income?',
      debate: 'Modern economies rely more on computers and software that depreciate quickly than on factories that last decades. Subtracting depreciation (“net” income) shrinks the pie and raises labor’s share, because nobody can actually spend worn-out equipment.',
      options: [
        {
          v: 'gross',
          label: 'Gross (keep depreciation in)',
          who: 'Karabarbounis',
          pro: 'Worn-out equipment uses real resources, and firms make hiring and investment decisions on gross output. It also avoids estimating depreciation.',
          con: 'Fast-depreciating computers and software inflate capital’s gross slice without making owners any richer.'
        },
        {
          v: 'net',
          label: 'Net (subtract depreciation)',
          who: 'Piketty; Rognlie; Bridgman',
          pro: 'Nobody can consume or take home depreciation; net income is the pie that workers and owners actually divide.',
          con: 'Depreciation is modeled rather than directly observed, so net measures carry more estimation error.'
        }
      ]
    },
    {
      id: 'ipp',
      q: 'Is software and R&D an investment or a business cost?',
      debate: 'Before 1999, BEA treated software and R&D as routine business expenses. Today it counts them as capital investment, adding them to GDP and capital income. Koh, Santaeulàlia-Llopis, and Zheng (2020) showed that this accounting change explains a large chunk of the measured post-1980 drop.',
      totalOnly: true,
      options: [
        {
          v: 'capitalized',
          label: 'Investment (BEA rules since 1999)',
          who: 'BEA; Karabarbounis',
          pro: 'Software, patents, and research generate revenue for years just like physical machines, so they belong in capital.',
          con: 'Much of software and R&D is produced by salaried workers; capitalizing it turns a labor cost into recorded capital income.'
        },
        {
          v: 'expensed',
          label: 'A cost (pre-1999 accounting)',
          who: 'Koh, Santaeulàlia-Llopis & Zheng (2020)',
          pro: 'Shows how much of the measured drop came from an accounting revision rather than a change in paychecks.',
          con: 'Treating durable software platforms like office supplies hides real capital that companies built and profit from.'
        }
      ]
    },
    {
      id: 'taxes',
      q: 'Sales and property taxes come off the top. Who bears them?',
      debate: 'Taxes on production sit between what consumers pay at the register and what workers and owners divide. Leaving them in the denominator treats them as if they went to capital.',
      options: [
        {
          v: 'split',
          label: 'Take them off the top (split proportionally)',
          who: 'Karabarbounis',
          pro: 'Sales and property taxes go to neither workers nor owners, so removing them leaves the true pie being split.',
          con: 'Assumes labor and capital bear indirect taxes in exact proportion to their income shares, which is an approximation.'
        },
        {
          v: 'capital',
          label: 'Leave them in the denominator',
          who: 'Plain GDP denominator',
          pro: 'Simplest possible formula: workers’ pay divided by everything the economy produces.',
          con: 'A state sales-tax increase shows up as a drop in labor’s share even if wages and profits did not budge.'
        }
      ]
    },
    {
      id: 'govt',
      q: 'Government makes no profit. Keep it in the economy-wide measure?',
      debate: 'In national accounts, government output is valued at cost—mostly payroll plus depreciation—so it books zero profit by definition. Keeping it in reflects all workers; removing it isolates private business.',
      totalOnly: true,
      options: [
        {
          v: 'in',
          label: 'Keep government in',
          who: 'Karabarbounis',
          pro: 'Government is a major employer; teachers, nurses, and public workers are part of how national income is divided.',
          con: 'Because government books no profit by accounting convention, changes in public-sector size mechanically tilt the ratio.'
        },
        {
          v: 'out',
          label: 'Private economy only',
          who: 'Private production view',
          pro: 'Focuses strictly on market businesses where wages and profits actually compete.',
          con: 'Government’s share of GDP swung sharply during World War II and Korea, which reshapes the early historical baseline.'
        }
      ]
    },
    {
      id: 'income',
      q: 'Measure total output by spending (GDP) or by incomes earned (GDI)?',
      debate: 'In theory, total spending (GDP) equals total income (GDI). In practice they differ by a small statistical discrepancy, which nudges the ratio slightly in individual years.',
      totalOnly: true,
      options: [
        {
          v: 'gdp',
          label: 'Spending side (GDP)',
          who: 'Karabarbounis',
          pro: 'The standard denominator everyone recognizes and cites.',
          con: 'Pairs income-side wages on top with spending-side output on the bottom, so the statistical discrepancy creeps in.'
        },
        {
          v: 'gdi',
          label: 'Income side (GDI)',
          who: 'Income-side purists',
          pro: 'Takes both numerator and denominator from the exact same income accounts.',
          con: 'In practice it barely moves the long-run trend—the two track each other closely.'
        }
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

  const SERIES_BLS = BLS.quarterly.map(d => ({ x: d[0] + (d[1] - 1) * 0.25, y: d[2] }));
  const SERIES_CORP = computeMeasure({ scope: 'corporate' });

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
     True Left-to-Right SVG ClipPath Line Chart Renderer
     ========================================================= */
  const activeAnims = new WeakMap();

  function drawChart(svgEl, opts) {
    if (activeAnims.has(svgEl)) {
      cancelAnimationFrame(activeAnims.get(svgEl));
      activeAnims.delete(svgEl);
    }

    const W = opts.width || 960;
    const H = opts.height || 390;
    const pad = opts.compact
      ? { top: 16, right: 118, bottom: 28, left: 38 }
      : { top: 22, right: 175, bottom: 34, left: 44 };
    const startYear = opts.startYear || 1980;
    const endYear = 2026.75;
    const plotW = W - pad.left - pad.right;
    const plotH = H - pad.top - pad.bottom;

    const visible = opts.series.filter(s => s.show !== false);
    const allPts = [];
    visible.forEach(s => {
      s.pts.forEach(p => { if (p.x >= startYear) allPts.push(p.y); });
    });

    let yMin = allPts.length ? Math.floor((Math.min(...allPts) - 2.5) / 5) * 5 : 50;
    let yMax = allPts.length ? Math.ceil((Math.max(...allPts) + 2.5) / 5) * 5 : 75;
    if (yMax - yMin < 15) { yMin -= 2; yMax += 3; }

    const sx = x => pad.left + ((x - startYear) / (endYear - startYear)) * plotW;
    const sy = y => pad.top + ((yMax - y) / (yMax - yMin)) * plotH;

    const NS = 'http://www.w3.org/2000/svg';
    const el = (tag, attrs, text) => {
      const n = document.createElementNS(NS, tag);
      if (attrs) Object.keys(attrs).forEach(k => n.setAttribute(k, attrs[k]));
      if (text !== undefined) n.textContent = text;
      return n;
    };

    svgEl.setAttribute('viewBox', `0 0 ${W} ${H}`);
    svgEl.replaceChildren();

    // Unique clipPath for strict left-to-right chronological unfold
    const clipId = 'clip-' + (svgEl.id || Math.random().toString(36).slice(2));
    const defs = el('defs');
    const clip = el('clipPath', { id: clipId });
    const clipRect = el('rect', {
      x: pad.left,
      y: pad.top - 8,
      width: opts.animate ? 0 : plotW + 10,
      height: plotH + 16
    });
    clip.appendChild(clipRect);
    defs.appendChild(clip);
    svgEl.appendChild(defs);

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
        fill: '#4e5c5e', 'font-size': opts.compact ? 11.5 : 12.5, 'font-family': 'Jost, Arial, sans-serif'
      }, y + '%'));
    }

    // X ticks
    const xTicks = startYear <= 1950
      ? [1950, 1960, 1970, 1980, 1990, 2000, 2010, 2020]
      : [1980, 1990, 2000, 2010, 2020];
    xTicks.forEach(yr => {
      const px = sx(yr);
      svgEl.appendChild(el('line', {
        x1: px, y1: H - pad.bottom, x2: px, y2: H - pad.bottom + 5,
        stroke: '#4e5c5e', 'stroke-width': 1
      }));
      svgEl.appendChild(el('text', {
        x: px, y: H - pad.bottom + 20, 'text-anchor': 'middle',
        fill: '#4e5c5e', 'font-size': opts.compact ? 11.5 : 12.5, 'font-family': 'Jost, Arial, sans-serif'
      }, String(yr)));
    });
    svgEl.appendChild(el('line', {
      x1: pad.left, y1: H - pad.bottom, x2: W - pad.right, y2: H - pad.bottom,
      stroke: '#16191d', 'stroke-width': 1.2
    }));

    // Clipped group for all data lines
    const lineGroup = el('g', { 'clip-path': `url(#${clipId})` });
    svgEl.appendChild(lineGroup);

    const labels = [];

    visible.forEach(s => {
      const pts = s.pts.filter(p => p.x >= startYear);
      if (!pts.length) return;
      const d = pts.map((p, i) => (i ? 'L' : 'M') + sx(p.x).toFixed(1) + ',' + sy(p.y).toFixed(1)).join(' ');
      const path = el('path', {
        d,
        fill: 'none',
        stroke: s.color,
        'stroke-width': s.bold ? 4.2 : (s.muted ? 2.0 : 2.9),
        'stroke-opacity': s.muted ? 0.42 : 1,
        'stroke-linejoin': 'round',
        'stroke-linecap': 'round'
      });
      lineGroup.appendChild(path);

      const last = pts[pts.length - 1];
      const endX = sx(last.x);
      const endDot = el('circle', {
        cx: endX, cy: sy(last.y), r: s.bold ? 5 : (s.muted ? 3 : 4),
        fill: s.color, 'fill-opacity': s.muted ? 0.5 : 1,
        opacity: opts.animate ? 0 : 1
      });
      if (opts.animate) endDot.classList.add('fade-end');
      svgEl.appendChild(endDot);

      labels.push({
        y: sy(last.y),
        x: W - pad.right + 12,
        endX,
        name: s.label,
        val: last.y.toFixed(1) + '%',
        color: s.color,
        bold: !!s.bold,
        muted: !!s.muted,
        endDot,
        shown: !opts.animate
      });
    });

    // Collision resolution for right-side direct labels
    labels.sort((a, b) => a.y - b.y);
    const minGap = opts.compact ? 30 : 36;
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
      const targetOpacity = lb.muted ? 0.55 : 1;
      const g = el('g', { opacity: opts.animate ? 0 : targetOpacity });
      if (opts.animate) g.classList.add('fade-end');
      g.appendChild(el('text', {
        x: lb.x, y: lb.y - 1, fill: lb.color,
        'font-size': lb.bold ? 13.5 : (opts.compact ? 12 : 12.5),
        'font-weight': lb.bold ? 700 : 600,
        'font-family': 'Jost, Arial, sans-serif'
      }, lb.name));
      g.appendChild(el('text', {
        x: lb.x, y: lb.y + 14, fill: lb.bold ? '#16191d' : '#4e5c5e',
        'font-size': lb.bold ? 13 : (opts.compact ? 11.5 : 12),
        'font-weight': lb.bold ? 600 : 400,
        'font-family': 'Jost, Arial, sans-serif'
      }, lb.val));
      svgEl.appendChild(g);
      lb.labelGroup = g;
      lb.targetOpacity = targetOpacity;
    });

    // Strict left-to-right animation via requestAnimationFrame
    if (opts.animate) {
      const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      const finishAll = () => {
        clipRect.setAttribute('width', plotW + 10);
        labels.forEach(lb => {
          lb.endDot.setAttribute('opacity', '1');
          lb.labelGroup.setAttribute('opacity', String(lb.targetOpacity));
          lb.shown = true;
        });
        if (opts.yearLiveEl) opts.yearLiveEl.textContent = startYear + '–2026';
      };

      if (reduced) {
        finishAll();
      } else {
        const duration = opts.duration || 1700;
        const startTime = performance.now();
        const tick = now => {
          const raw = Math.max(0, Math.min(1, (now - startTime) / duration));
          // Smooth left-to-right ease-out
          const eased = 1 - Math.pow(1 - raw, 2.2);
          const curW = Math.max(0, eased * (plotW + 10));
          clipRect.setAttribute('width', curW.toFixed(1));
          const curX = pad.left + curW;
          const curYr = Math.min(2026, Math.round(startYear + eased * (2026 - startYear)));
          if (opts.yearLiveEl) opts.yearLiveEl.textContent = raw < 1 ? String(curYr) : `${startYear}–2026`;

          labels.forEach(lb => {
            if (!lb.shown && curX >= lb.endX - 2) {
              lb.endDot.setAttribute('opacity', '1');
              lb.labelGroup.setAttribute('opacity', String(lb.targetOpacity));
              lb.shown = true;
            }
          });

          if (raw < 1) {
            activeAnims.set(svgEl, requestAnimationFrame(tick));
          } else {
            finishAll();
            activeAnims.delete(svgEl);
          }
        };
        activeAnims.set(svgEl, requestAnimationFrame(tick));
      }
    } else if (opts.yearLiveEl) {
      opts.yearLiveEl.textContent = startYear + '–2026';
    }

    // Hover crosshair & readout
    if (opts.readoutEl) {
      const guide = el('line', {
        x1: 0, y1: pad.top, x2: 0, y2: H - pad.bottom,
        stroke: '#16191d', 'stroke-width': 1, 'stroke-dasharray': '3 3', visibility: 'hidden'
      });
      svgEl.appendChild(guide);
      const hit = el('rect', {
        x: pad.left, y: pad.top, width: plotW, height: plotH,
        fill: 'transparent', style: 'cursor:crosshair'
      });
      svgEl.appendChild(hit);

      hit.addEventListener('mousemove', ev => {
        const rect = svgEl.getBoundingClientRect();
        const mx = ((ev.clientX - rect.left) / rect.width) * W;
        const yr = Math.round(startYear + ((mx - pad.left) / plotW) * (endYear - startYear));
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
        opts.readoutEl.textContent = 'Hover across the chart to inspect annual values.';
      });
      opts.readoutEl.textContent = 'Hover across the chart to inspect annual values.';
    }
  }

  /* =========================================================
     Application State & Rendering
     ========================================================= */
  const state = {
    startYear: 1980,
    show: { bls: true, corp: true, own: false },
    panel: 'none', // 'none' | 'qa' | 'expert'
    qaStep: 0,
    qaDone: false,
    choices: Object.assign({}, DEFAULTS)
  };

  function renderChart(animate) {
    const ownPts = computeMeasure(state.choices);
    const ownActive = state.show.own;

    const series = [
      {
        id: 'bls',
        label: 'BLS nonfarm business',
        color: '#0f5c66',
        pts: SERIES_BLS,
        show: state.show.bls,
        muted: ownActive
      },
      {
        id: 'corp',
        label: 'BEA corporate',
        color: '#d55e00',
        pts: SERIES_CORP,
        show: state.show.corp,
        muted: ownActive
      },
      {
        id: 'own',
        label: 'Your measure',
        color: '#16191d',
        pts: ownPts,
        show: ownActive,
        bold: true
      }
    ];

    drawChart(document.getElementById('main-chart'), {
      series,
      startYear: state.startYear,
      animate: !!animate,
      readoutEl: document.getElementById('main-readout'),
      yearLiveEl: document.getElementById('chart-year-live')
    });

    // Update 2 benchmark summary lines
    const bBls = changeOver(SERIES_BLS, state.startYear);
    const bCorp = changeOver(SERIES_CORP, state.startYear);
    document.getElementById('stat-bls').textContent = `${bBls.last.y.toFixed(1)}%`;
    document.getElementById('delta-bls').textContent = `${fmtSigned(bBls.diff)} since ${state.startYear} (through 2026 Q3)`;
    document.getElementById('stat-corp').textContent = `${bCorp.last.y.toFixed(1)}%`;
    document.getElementById('delta-corp').textContent = `${fmtSigned(bCorp.diff)} since ${state.startYear} (through 2025)`;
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
    const qs = activeQuestions(state.choices);
    if (state.qaStep >= qs.length) state.qaStep = qs.length - 1;
    const ownPts = computeMeasure(state.choices);
    const ownChg = changeOver(ownPts, state.startYear);

    if (state.qaDone) {
      const bBls = changeOver(SERIES_BLS, state.startYear);
      const bCorp = changeOver(SERIES_CORP, state.startYear);
      const listHtml = qs.map(q => {
        const chosen = q.options.find(o => o.v === state.choices[q.id]);
        return `<li><strong>${q.q.split('?')[0]}:</strong> ${chosen ? chosen.label : ''}</li>`;
      }).join('');

      panel.innerHTML = `
        <div class="qa-top">
          <span class="qa-step-label">Walkthrough complete</span>
          <span class="qa-live-stat">Your measure: ${ownChg.last.y.toFixed(1)}% in 2025 <span>(${fmtSigned(ownChg.diff)} since ${state.startYear})</span></span>
        </div>
        <div class="qa-summary-grid">
          <div>
            <h3 class="qa-q">Where your definition lands</h3>
            <div class="qa-summary-big">${fmtSigned(ownChg.diff)}</div>
            <p class="qa-debate">Under your choices, labor’s share moved from ${ownChg.first.y.toFixed(1)}% in ${state.startYear} to ${ownChg.last.y.toFixed(1)}% in 2025. Over the same period, BLS nonfarm business moved ${fmtSigned(bBls.diff)} and BEA corporate moved ${fmtSigned(bCorp.diff)}.</p>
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
            <button type="button" class="btn-ghost" id="qa-clear">Hide my measure</button>
          </div>
        </div>
      `;
      document.getElementById('qa-edit').onclick = () => { state.qaDone = false; state.qaStep = 0; renderQA(); };
      document.getElementById('qa-unfold').onclick = () => renderChart(true);
      document.getElementById('qa-clear').onclick = () => {
        state.show.own = false;
        document.getElementById('chk-own').checked = false;
        state.panel = 'none';
        renderChart(false);
        renderPanels();
      };
      return;
    }

    const q = qs[state.qaStep];
    const currentOpt = q.options.find(o => o.v === state.choices[q.id]) || q.options[0];
    const baseDiff = ownChg.diff;
    const prog = qs.map((_, i) => `<span class="${i < state.qaStep ? 'done' : i === state.qaStep ? 'now' : ''}"></span>`).join('');

    const optsHtml = q.options.map(o => {
      const testCh = Object.assign({}, state.choices, { [q.id]: o.v });
      const blocked = testCh.scope === 'total' && testCh.dep === 'net' && testCh.ipp === 'expensed';
      const testPts = computeMeasure(testCh);
      const shift = changeOver(testPts, state.startYear).diff - baseDiff;
      const shiftLabel = blocked ? 'Unavailable with net'
        : Math.abs(shift) < 0.05 ? 'Selected'
        : (shift > 0 ? '+' : '−') + Math.abs(shift).toFixed(1) + ' pp';
      return `<button type="button" class="qa-opt" data-val="${o.v}" aria-pressed="${state.choices[q.id] === o.v}" ${blocked ? 'disabled' : ''}>
        <span><span class="qa-opt-main">${o.label}</span><span class="qa-opt-who">${o.who}</span></span>
        <span class="qa-opt-shift">${shiftLabel}</span>
      </button>`;
    }).join('');

    panel.innerHTML = `
      <div class="qa-top">
        <span class="qa-step-label">Question ${state.qaStep + 1} of ${qs.length}</span>
        <span class="qa-live-stat">Your measure: ${ownChg.last.y.toFixed(1)}% in 2025 <span>(${fmtSigned(ownChg.diff)} since ${state.startYear})</span></span>
      </div>
      <div class="qa-progress" aria-hidden="true">${prog}</div>
      <div class="qa-grid">
        <div>
          <h3 class="qa-q">${q.q}</h3>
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
          <button type="button" class="btn-primary" id="qa-next">${state.qaStep === qs.length - 1 ? 'See your result' : 'Next question'}</button>
        </div>
      </div>
    `;

    panel.querySelectorAll('.qa-opt').forEach(btn => {
      btn.onclick = () => {
        state.choices[q.id] = btn.dataset.val;
        if (state.choices.scope === 'total' && state.choices.dep === 'net' && state.choices.ipp === 'expensed') {
          state.choices.ipp = 'capitalized';
        }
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
  }

  function renderExpert() {
    const ownPts = computeMeasure(state.choices);
    const ownChg = changeOver(ownPts, state.startYear);
    document.getElementById('expert-delta').textContent =
      `Your measure: ${ownChg.last.y.toFixed(1)}% in 2025 (${fmtSigned(ownChg.diff)} since ${state.startYear})`;

    const grid = document.getElementById('expert-grid');
    grid.replaceChildren();
    activeQuestions(state.choices).forEach(q => {
      const grp = document.createElement('div');
      grp.className = 'expert-group';
      const lbl = document.createElement('span');
      lbl.className = 'expert-q';
      lbl.textContent = q.q;
      grp.appendChild(lbl);
      const wrap = document.createElement('div');
      wrap.className = 'expert-radios';
      q.options.forEach(o => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'expert-radio';
        b.textContent = o.label;
        b.setAttribute('aria-pressed', String(state.choices[q.id] === o.v));
        const blocked = state.choices.scope === 'total' && (
          (q.id === 'dep' && o.v === 'net' && state.choices.ipp === 'expensed') ||
          (q.id === 'ipp' && o.v === 'expensed' && state.choices.dep === 'net')
        );
        if (blocked) b.disabled = true;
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

  function renderHomePreview(animate) {
    drawChart(document.getElementById('home-preview-svg'), {
      series: [
        { id: 'bls', label: 'BLS nonfarm', color: '#0f5c66', pts: SERIES_BLS },
        { id: 'corp', label: 'BEA corporate', color: '#d55e00', pts: SERIES_CORP }
      ],
      startYear: 1980,
      width: 560,
      height: 235,
      compact: true,
      animate: !!animate,
      duration: 1600
    });
  }

  /* =========================================================
     Wire up controls
     ========================================================= */
  document.querySelectorAll('.window-toggle button').forEach(b => {
    b.onclick = () => {
      state.startYear = Number(b.dataset.start);
      document.querySelectorAll('.window-toggle button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
      renderChart(true);
      renderPanels();
    };
  });

  ['bls', 'corp', 'own'].forEach(k => {
    document.getElementById('chk-' + k).onchange = ev => {
      state.show[k] = ev.target.checked;
      renderChart(false);
    };
  });

  document.getElementById('btn-replay').onclick = () => renderChart(true);
  document.getElementById('home-replay').onclick = () => renderHomePreview(true);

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
  document.getElementById('expert-reset').onclick = () => {
    state.choices = Object.assign({}, DEFAULTS);
    renderChart(false);
    renderExpert();
  };

  // Initial load: unfold left-to-right!
  renderChart(true);
  renderHomePreview(true);
})();
