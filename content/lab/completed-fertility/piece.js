// Completed Fertility: children ever born to women, by age, survey year and birth cohort.
// Data: the embedded CSV (<script id="lab-data">, filled from data/completed_fertility.csv at publish time). Nothing is recomputed here:
// the 3-year age average is the precomputed avg_no_children_3_year column, swapped in for avg_no_children. Birth cohort = year - age.
// Drawing: vendored d3 only. No framework, no network.
(function () {
  'use strict';

  var VIEWS = {
    'age': {
      x: 'age', by: 'year', xLabel: 'Age', serieslabel: 'Survey years',
      title: 'Completed fertility, by age', sub: 'Each line is a survey year.',
      head: function (x) { return 'Age ' + x; }, name: function (k) { return String(k); }, end: function (k) { return String(k); }
    },
    'year': {
      x: 'year', by: 'age', xLabel: 'Survey year', serieslabel: 'Ages',
      title: 'Completed fertility, by survey year', sub: 'Each line is an age.',
      head: function (x) { return String(x); }, name: function (k) { return 'Age ' + k; }, end: function (k) { return String(k); }
    },
    'cohort-age': {
      x: 'age', by: 'cohort', xLabel: 'Age', serieslabel: 'Birth years',
      title: 'Completed fertility, by birth cohort across ages', sub: 'Each line is a birth cohort (survey year minus age), followed from young ages to older ones.',
      head: function (x) { return 'Age ' + x; }, name: function (k) { return 'Born ' + k; }, end: function (k) { return String(k); }
    },
    'cohort-year': {
      x: 'year', by: 'cohort', xLabel: 'Survey year', serieslabel: 'Birth years',
      title: 'Completed fertility, by birth cohort across years', sub: 'Each line is a birth cohort (survey year minus age), shown in the survey years it was observed.',
      head: function (x) { return String(x); }, name: function (k) { return 'Born ' + k; }, end: function (k) { return String(k); }
    }
  };
  var DEFAULTS = { year: [2000, 2024], age: [25, 30, 35, 42], cohort: [1980, 1986, 1990] };
  var MAX_LABELLED = 10;     // direct end labels up to this many lines; beyond it lines run on a light-to-dark ramp
  var MAX_TIP_ROWS = 12;

  var $ = function (id) { return document.getElementById(id); };
  var chartEl = $('chart'), chipsEl = $('chips'), tipEl = null, root = document.querySelector('.lab-piece');

  function fail(msg) { chartEl.textContent = msg; throw new Error(msg); }

  // ---- data -------------------------------------------------------------------------------------------------------------------------------
  var dataEl = $('lab-data');
  var lines = (dataEl ? dataEl.textContent : '').trim().split('\n');
  if (lines.length < 2 || lines[0].trim() !== 'YEAR,AGE,avg_no_children,avg_no_children_3_year') fail('The data did not load. Expected the completed_fertility.csv header.');
  var rows = [];
  for (var i = 1; i < lines.length; i++) {
    var f = lines[i].split(',');
    var year = parseInt(f[0], 10), age = parseInt(f[1], 10), raw = parseFloat(f[2]), sm = parseFloat(f[3]);
    if (!isFinite(year) || !isFinite(age) || !isFinite(raw)) continue;
    rows.push({ year: year, age: age, cohort: year - age, raw: raw, sm: isFinite(sm) ? sm : null });
  }
  if (!rows.length) fail('The data did not load: no rows.');
  var index = {}, keys = {};
  ['year', 'age', 'cohort'].forEach(function (dim) {
    index[dim] = d3.group(rows, function (r) { return r[dim]; });
    keys[dim] = Array.from(index[dim].keys()).sort(d3.ascending);
  });

  // ---- state ------------------------------------------------------------------------------------------------------------------------------
  var state = { view: 'age', smooth: true, sel: {} };
  Object.keys(DEFAULTS).forEach(function (dim) {
    state.sel[dim] = DEFAULTS[dim].filter(function (k) { return index[dim].has(k); });
  });

  function seriesList() {
    var v = VIEWS[state.view], out = [];
    state.sel[v.by].slice().sort(d3.ascending).forEach(function (key) {
      var pts = (index[v.by].get(key) || []).map(function (r) { return { x: r[v.x], y: state.smooth ? r.sm : r.raw }; })
        .filter(function (p) { return p.y !== null && isFinite(p.y); }).sort(function (a, b) { return a.x - b.x; });
      if (pts.length) out.push({ key: key, pts: pts });
    });
    return out;
  }

  function colors(n) {
    var cs = getComputedStyle(root), pal = [];
    for (var k = 1; k <= 8; k++) pal.push(cs.getPropertyValue('--s' + k).trim() || '#2c3254');
    if (n <= pal.length) return function (i) { return pal[i]; };
    return function (i) { return d3.interpolateBlues(0.4 + 0.6 * (n === 1 ? 1 : i / (n - 1))); };
  }

  // ---- drawing ----------------------------------------------------------------------------------------------------------------------------
  var hover = null;          // { xs: [...], i: index of the highlighted x } for the current draw
  var lastWidth = 0;

  function draw() {
    var v = VIEWS[state.view], list = seriesList(), n = list.length;
    $('chart-title').textContent = v.title;
    $('chart-sub').textContent = v.sub + (state.smooth ? ' Three-year age average.' : ' Single-age values, unsmoothed.');
    $('chart-note').textContent = n === 0 ? 'Select at least one line below.' : (n > MAX_LABELLED ? 'Lines run from the earliest (light) to the latest (dark). Hover or tap the chart to read values.' : '');
    d3.select(chartEl).selectAll('svg').remove();
    chartEl.querySelectorAll('.tip').forEach(function (t) { t.remove(); });
    hover = null;

    var w = Math.max(240, Math.floor(chartEl.clientWidth)), h = Math.round(Math.min(620, Math.max(380, w * 0.66)));
    var labelled = n > 0 && n <= MAX_LABELLED, many = n > MAX_LABELLED;      // with many lines the hovered line is highlighted and named instead of listing anonymous values
    var m = { top: 26, left: 36, bottom: 46, right: labelled ? 46 : 14 };
    var iw = w - m.left - m.right, ih = h - m.top - m.bottom;

    var allX = d3.merge(list.map(function (s) { return s.pts.map(function (p) { return p.x; }); }));
    // The x range is the view's full data range, whatever is selected, so the axis does not jump when a chip is toggled (as in the original).
    var xd = d3.extent(keys[v.x]);
    if (xd[0] === xd[1]) xd = [xd[0] - 1, xd[1] + 1];
    var ymax = n ? d3.max(list, function (s) { return d3.max(s.pts, function (p) { return p.y; }); }) : 2;
    var x = d3.scaleLinear().domain(xd).range([0, iw]);
    var y = d3.scaleLinear().domain([0, ymax]).nice().range([ih, 0]);
    var color = colors(n);

    var svg = d3.select(chartEl).append('svg').attr('width', w).attr('height', h).attr('viewBox', '0 0 ' + w + ' ' + h)
      .attr('role', 'img').attr('tabindex', 0)
      .attr('aria-label', v.title + '. ' + n + ' line' + (n === 1 ? '' : 's') + ' shown. Use the left and right arrow keys to read values.');
    var g = svg.append('g').attr('transform', 'translate(' + m.left + ',' + m.top + ')');

    // grid and y axis
    var yt = y.ticks(Math.max(3, Math.floor(ih / 70)));
    g.append('g').attr('class', 'grid').selectAll('line').data(yt).join('line').attr('x1', 0).attr('x2', iw).attr('y1', y).attr('y2', y);
    g.append('g').selectAll('text').data(yt).join('text').attr('x', -6).attr('y', y).attr('dy', '0.32em').attr('text-anchor', 'end').text(d3.format('.1f'));
    svg.append('text').attr('class', 'axis-title').attr('x', 2).attr('y', 14).text('Children ever born per woman');
    // x axis
    var xt = x.ticks(Math.max(3, Math.floor(iw / 58))).filter(function (t) { return t === Math.round(t); });
    g.append('line').attr('class', 'axis-line').attr('x1', 0).attr('x2', iw).attr('y1', ih).attr('y2', ih);
    g.append('g').selectAll('text').data(xt).join('text').attr('x', x).attr('y', ih + 18).attr('text-anchor', 'middle').text(d3.format('d'));
    g.append('text').attr('class', 'axis-title').attr('x', iw / 2).attr('y', ih + 40).attr('text-anchor', 'middle').text(v.xLabel);

    if (!n) {
      g.append('text').attr('x', iw / 2).attr('y', ih / 2).attr('text-anchor', 'middle').text('No lines selected');
    }

    // lines
    var line = d3.line().x(function (p) { return x(p.x); }).y(function (p) { return y(p.y); }).curve(d3.curveMonotoneX);
    var baseWidth = iw < 260 ? 2.25 : 2.75;
    var paths = g.append('g').selectAll('path').data(list).join('path').attr('class', 'line').attr('data-key', function (s) { return s.key; })
      .attr('fill', 'none').attr('stroke', function (s, i) { return color(i); }).attr('stroke-width', baseWidth)
      .attr('stroke-linejoin', 'round').attr('stroke-linecap', 'round').attr('d', function (s) { return line(s.pts); });
    function resetLines() { paths.attr('opacity', 1).attr('stroke-width', baseWidth); }

    // direct labels at the end of each line, nudged apart
    if (labelled) {
      var ends = list.map(function (s, i) { var p = s.pts[s.pts.length - 1]; return { s: s, i: i, px: x(p.x), py: y(p.y), ly: y(p.y) }; })
        .sort(function (a, b) { return a.py - b.py; });
      for (var e = 1; e < ends.length; e++) if (ends[e].ly < ends[e - 1].ly + 13) ends[e].ly = ends[e - 1].ly + 13;
      g.append('g').selectAll('text').data(ends).join('text').attr('class', 'end-label').attr('x', function (d) { return d.px + 6; })
        .attr('y', function (d) { return d.ly; }).attr('dy', '0.32em').style('fill', function (d) { return color(d.i); })
        .text(function (d) { return v.end(d.s.key); });
    }

    // hover: a vertical rule, a dot on each line, and a tooltip with every value at the nearest x
    var xs = Array.from(new Set(allX)).sort(d3.ascending);
    var rule = g.append('line').attr('class', 'hover-rule').attr('y1', 0).attr('y2', ih).style('display', 'none');
    var dots = g.append('g');
    var tip = document.createElement('div'); tip.className = 'tip'; tip.hidden = true; chartEl.appendChild(tip);

    function show(i, focusKey) {
      if (!xs.length) return;
      i = Math.max(0, Math.min(xs.length - 1, i)); hover = { xs: xs, i: i };
      var xv = xs[i], px = x(xv);
      rule.style('display', null).attr('x1', px).attr('x2', px);
      var items = [], focus = many && focusKey !== undefined && focusKey !== null;
      list.forEach(function (s, si) {
        if (focus && s.key !== focusKey) return;
        var p = s.pts.filter(function (q) { return q.x === xv; })[0];
        if (p) items.push({ name: focus ? v.head(xv) : v.name(s.key), y: p.y, c: color(si) });
      });
      if (focus) paths.attr('opacity', function (s) { return s.key === focusKey ? 1 : 0.12; }).attr('stroke-width', function (s) { return s.key === focusKey ? baseWidth + 1.25 : baseWidth; });
      else resetLines();
      dots.selectAll('circle').data(items).join('circle').attr('cx', px).attr('cy', function (d) { return y(d.y); }).attr('r', 4.5)
        .attr('fill', function (d) { return d.c; }).attr('stroke', '#fff').attr('stroke-width', 1.5);
      tip.textContent = '';
      var head = document.createElement('b'); head.textContent = focus ? v.name(focusKey) : v.head(xv); tip.appendChild(head);
      items.slice().sort(function (a, b) { return b.y - a.y; }).slice(0, MAX_TIP_ROWS).forEach(function (it) {
        var row = document.createElement('div'), l = document.createElement('span'), sw = document.createElement('i'), val = document.createElement('span');
        sw.style.background = it.c; l.appendChild(sw); l.appendChild(document.createTextNode(it.name));
        val.className = 'v'; val.textContent = it.y.toFixed(2); row.appendChild(l); row.appendChild(val); tip.appendChild(row);
      });
      if (items.length > MAX_TIP_ROWS) { var more = document.createElement('div'); more.className = 'more'; more.textContent = '+ ' + (items.length - MAX_TIP_ROWS) + ' more lines'; tip.appendChild(more); }
      if (!items.length) { var none = document.createElement('div'); none.className = 'more'; none.textContent = 'No data here'; tip.appendChild(none); }
      tip.hidden = false;
      var tw = tip.offsetWidth, th = tip.offsetHeight, left = m.left + px + 14;
      if (left + tw > w) left = m.left + px - tw - 14;
      tip.style.left = Math.max(0, left) + 'px'; tip.style.top = Math.max(0, Math.min(h - th - 4, m.top + 8)) + 'px';
    }
    function hide() { rule.style('display', 'none'); dots.selectAll('circle').remove(); tip.hidden = true; hover = null; resetLines(); }
    // The line nearest the pointer at the nearest x (used only when many lines are drawn).
    function nearestLine(pt, i) {
      var xv = xs[i], best = null, bestD = Infinity;
      list.forEach(function (s) { var p = s.pts.filter(function (q) { return q.x === xv; })[0]; if (!p) return; var d = Math.abs(y(p.y) - pt[1]); if (d < bestD) { bestD = d; best = s.key; } });
      return best;
    }
    function nearest(px) {
      var xv = x.invert(px), i = d3.bisectLeft(xs, xv);
      if (i > 0 && (i === xs.length || xv - xs[i - 1] < xs[i] - xv)) i -= 1;
      return i;
    }
    var overlay = g.append('rect').attr('class', 'hit').attr('width', iw).attr('height', ih).attr('fill', 'transparent');
    overlay.on('pointermove pointerdown', function (event) { var pt = d3.pointer(event, g.node()), i = nearest(pt[0]); show(i, many ? nearestLine(pt, i) : null); });
    overlay.on('pointerleave', function (event) { if (event.pointerType === 'mouse') hide(); });
    svg.on('keydown', function (event) {
      if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
        event.preventDefault();
        var cur = hover ? hover.i : (event.key === 'ArrowLeft' ? xs.length : -1);
        show(cur + (event.key === 'ArrowLeft' ? -1 : 1), null);
      } else if (event.key === 'Escape') hide();
    });
    svg.on('blur', hide);
    lastWidth = w;
  }

  // ---- controls ---------------------------------------------------------------------------------------------------------------------------
  function drawChips() {
    var v = VIEWS[state.view], sel = state.sel[v.by], list = seriesList(), color = colors(list.length);
    $('series-legend').textContent = v.serieslabel;
    var cols = {};
    list.forEach(function (s, i) { cols[s.key] = color(i); });
    chipsEl.textContent = '';
    keys[v.by].forEach(function (k) {
      var b = document.createElement('button'); b.type = 'button'; b.className = 'chip'; b.textContent = String(k);
      var on = sel.indexOf(k) >= 0; b.setAttribute('aria-pressed', on ? 'true' : 'false'); b.dataset.key = k;
      if (on && cols[k]) b.style.boxShadow = 'inset 0 -4px 0 ' + cols[k];
      chipsEl.appendChild(b);
    });
  }

  function update(scrollChips) {
    draw(); drawChips();
    var dlBtn = $('dl-png');
    if (dlBtn) dlBtn.disabled = seriesList().length === 0;
    if (scrollChips) chipsEl.scrollTop = state.view.indexOf('cohort') === 0 ? chipsEl.scrollHeight : 0;   // cohorts: show the recent ones first
  }

  chipsEl.addEventListener('click', function (e) {
    var b = e.target.closest('.chip'); if (!b) return;
    var by = VIEWS[state.view].by, k = +b.dataset.key, sel = state.sel[by], at = sel.indexOf(k);
    if (at >= 0) sel.splice(at, 1); else sel.push(k);
    var top = chipsEl.scrollTop; update(false); chipsEl.scrollTop = top;
  });
  $('sel-all').addEventListener('click', function () { var by = VIEWS[state.view].by; state.sel[by] = keys[by].slice(); var top = chipsEl.scrollTop; update(false); chipsEl.scrollTop = top; });
  $('sel-none').addEventListener('click', function () { state.sel[VIEWS[state.view].by] = []; var top = chipsEl.scrollTop; update(false); chipsEl.scrollTop = top; });
  document.querySelectorAll('input[name=view]').forEach(function (r) {
    r.addEventListener('change', function () { if (r.checked) { state.view = r.value; update(true); } });
  });
  $('smooth').addEventListener('change', function (e) { state.smooth = e.target.checked; update(false); });

  var pending = false;
  function onResize() {
    if (pending) return; pending = true;
    requestAnimationFrame(function () { pending = false; if (Math.floor(chartEl.clientWidth) !== lastWidth) draw(); });
  }
  if (window.ResizeObserver) new ResizeObserver(onResize).observe(chartEl); else window.addEventListener('resize', onResize);

  var dlPngBtn = $('dl-png');
  if (dlPngBtn) {
    dlPngBtn.addEventListener('click', function () {
      var svg = chartEl.querySelector('svg');
      var list = seriesList();
      if (!svg || !list.length) return;
      var v = VIEWS[state.view], color = colors(list.length);
      var legend = list.length <= MAX_LABELLED
        ? list.map(function (s, i) { return { label: v.name(s.key), color: color(i) }; })
        : [];
      MacroDeskPng.openTitleDialog({
        defaultTitle: $('chart-title').textContent,
        triggerBtn: dlPngBtn,
        onDownload: function (title) {
          MacroDeskPng.exportPng({
            title: title,
            subtitle: $('chart-sub').textContent,
            caption: 'Source: Census Bureau, CPS Fertility Supplement, via IPUMS CPS. Calculations by Mike Konczal.',
            legend: legend,
            svg: svg,
            inlineStyles: true,
            scaleToPlotWidth: true,
            stripSelectors: '.hover-rule, rect.hit',
            filename: 'completed-fertility_' + state.view + '.png'
          });
        }
      });
    });
  }

  state.smooth = $('smooth').checked;
  update(true);
})();
