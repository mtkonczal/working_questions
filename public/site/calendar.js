// Release calendar. Reads only the saved static file assets/calendar.json; no agency requests.
(function () {
  var DATA_URL = 'assets/calendar.json', BASE = '../';
  var MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];
  var DAYS = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
  var $ = function (id) { return document.getElementById(id); };
  var state = { data: null, y: 0, m: 0, agency: 'all', covered: false, day: null };

  function el(tag, attrs, kids) {
    var e = document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (k) { if (k === 'text') e.textContent = attrs[k]; else e.setAttribute(k, attrs[k]); });
    (kids || []).forEach(function (c) { e.appendChild(typeof c === 'string' ? document.createTextNode(c) : c); });
    return e;
  }
  function parts(d) { var p = d.split('-'); return { y: +p[0], m: +p[1], d: +p[2] }; }
  function weekday(y, m, d) { return new Date(Date.UTC(y, m - 1, d)).getUTCDay(); }
  function longDate(d) { var p = parts(d); return DAYS[weekday(p.y, p.m, p.d)] + ', ' + MONTHS[p.m - 1] + ' ' + p.d + ', ' + p.y; }
  function clock(t) {
    if (!t) return null;
    var h = +t.slice(0, 2), mi = t.slice(3, 5), pm = h >= 12; h = h % 12 || 12;
    return h + ':' + mi + ' ' + (pm ? 'p.m.' : 'a.m.');
  }
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  var today = releaseCalendarDate.today;

  function importedYears() {
    var s = {}; Object.keys(state.data.agencies).forEach(function (a) { state.data.agencies[a].years.forEach(function (y) { s[y] = true; }); });
    return s;
  }
  function passes(e) {
    return (state.agency === 'all' || e.agency === state.agency) && (!state.covered || e.covered);
  }
  // Undated (TBA) events belong to the month the agency targets (target_month, YYYY-MM). One with no
  // target month is listed in every month of the year its snapshot covers, never in other years.
  function tbaEvents() {
    var ym = state.y + '-' + pad(state.m);
    return state.data.events.filter(function (e) {
      if (e.release_date) return false;
      if (e.target_month) return e.target_month === ym;
      var sy = /-(\d{4})$/.exec(e.snapshot_id || '');
      return !!sy && +sy[1] === state.y;
    });
  }
  function monthLabel(ym) { return MONTHS[+ym.slice(5) - 1] + ' ' + ym.slice(0, 4); }
  function monthEvents() {
    var prefix = state.y + '-' + pad(state.m) + '-';
    return state.data.events.filter(function (e) { return e.release_date && e.release_date.indexOf(prefix) === 0; });
  }

  function renderGrid(evs) {
    var tbody = $('grid').querySelector('tbody'); tbody.innerHTML = '';
    var first = weekday(state.y, state.m, 1), n = new Date(Date.UTC(state.y, state.m, 0)).getUTCDate(), t = today();
    var counts = {}, cov = {};
    evs.filter(passes).forEach(function (e) { var d = +e.release_date.slice(8); counts[d] = (counts[d] || 0) + 1; if (e.covered) cov[d] = true; });
    var tr = el('tr');
    for (var i = 0; i < first; i++) tr.appendChild(el('td', { 'class': 'blank' }));
    for (var d = 1; d <= n; d++) {
      if (tr.children.length === 7) { tbody.appendChild(tr); tr = el('tr'); }
      var c = counts[d] || 0;
      var b = el('button', { type: 'button', 'class': 'day' + (cov[d] ? ' has-covered' : '') + (t.y === state.y && t.m === state.m && t.d === d ? ' today' : ''),
        'aria-pressed': String(state.day === d), 'data-day': d,
        'aria-label': MONTHS[state.m - 1] + ' ' + d + ': ' + (c ? c + (c === 1 ? ' release' : ' releases') : 'no releases') + (cov[d] ? ', includes covered here' : '') },
        [el('span', { 'class': 'n', text: d }), el('span', { 'class': 'c', text: c ? String(c) : '' })]);
      if (b.classList.contains('today')) b.setAttribute('aria-current', 'date');
      b.addEventListener('click', function () { var v = +this.getAttribute('data-day'); state.day = state.day === v ? null : v; render(); });
      tr.appendChild(el('td', {}, [b]));
    }
    while (tr.children.length < 7) tr.appendChild(el('td', { 'class': 'blank' }));
    tbody.appendChild(tr);
  }

  function eventNode(e) {
    var t = e.schedule_status === 'TBA' ? 'TBA' : (clock(e.release_time) || 'Time not listed');
    var name = el('span', { 'class': 'name' }, [e.official_title + (e.reference_period && e.official_title.indexOf(e.reference_period) < 0 ? ' · ' + e.reference_period : '')]);
    if (e.covered) name.appendChild(el('span', { 'class': 'tag', text: 'Covered here' }));
    var dl = el('dl');
    function row(k, v) { if (v) { dl.appendChild(el('dt', { text: k })); dl.appendChild(typeof v === 'string' ? el('dd', { text: v }) : el('dd', {}, [v])); } }
    row('Release', e.official_title);
    row('Agency', e.agency);
    row('When', e.release_date ? longDate(e.release_date) + (e.release_time ? ', ' + clock(e.release_time) + ' ET' : ', time not listed')
      : 'Date to be announced' + (e.target_month ? ' (' + e.agency + ' expects ' + monthLabel(e.target_month) + ')' : ''));
    row('Period', e.reference_period);
    row('Estimate', e.estimate_stage ? e.estimate_stage.charAt(0).toUpperCase() + e.estimate_stage.slice(1) : null);
    row('Status', e.schedule_status === 'scheduled' ? null : e.schedule_status.charAt(0).toUpperCase() + e.schedule_status.slice(1));
    row('Source', el('a', { href: e.source_url, text: 'Official ' + e.agency + ' schedule' }));
    if (e.covered) row('Analysis', el('a', { href: BASE + e.analysis_url, text: e.analysis_label }));
    return el('li', {}, [el('details', { 'class': e.covered ? 'covered' : '' }, [el('summary', {}, [el('span', { 'class': 't', text: t }), name]), el('div', { 'class': 'detail' }, [dl])])]);
  }

  function renderAgenda(evs) {
    var host = $('agenda'); host.innerHTML = '';
    var list = evs.filter(passes);
    var tba = tbaEvents().filter(passes);
    if (state.day) list = list.filter(function (e) { return +e.release_date.slice(8) === state.day; });
    var label = MONTHS[state.m - 1] + ' ' + state.y;
    $('dayfilter').hidden = !state.day;
    if (state.day) $('dayfilter-text').textContent = 'Showing ' + longDate(state.y + '-' + pad(state.m) + '-' + pad(state.day)) + '.';
    var groups = {}, order = [];
    list.forEach(function (e) { if (!groups[e.release_date]) { groups[e.release_date] = []; order.push(e.release_date); } groups[e.release_date].push(e); });
    order.forEach(function (d) {
      var ul = el('ul', { 'class': 'items' }); groups[d].forEach(function (e) { ul.appendChild(eventNode(e)); });
      host.appendChild(el('div', { 'class': 'dategroup' }, [el('h3', { text: longDate(d) }), ul]));
    });
    if (tba.length && !state.day) {
      var u = el('ul', { 'class': 'items' }); tba.forEach(function (e) { u.appendChild(eventNode(e)); });
      host.appendChild(el('div', { 'class': 'dategroup' }, [el('h3', { text: tba.every(function (e) { return e.target_month; }) ? 'Expected in ' + label + ', date to be announced' : 'Date to be announced' }), u]));
    }
    var msg = '';
    var all = monthEvents();
    if (!importedYears()[state.y]) msg = state.y + ' has not been imported, so no releases are shown. This does not mean there are none. It can be imported with calendar/scripts/import.R (see calendar/README.md).';
    else if (!all.length && !tba.length) msg = 'No imported releases in ' + label + '.';
    else if (!list.length && !tba.length) msg = state.day ? 'No releases match the filters on this day.' : 'No releases in ' + label + ' match the filters. Clear a filter to see the ' + all.length + ' imported releases.';
    else msg = list.length + (list.length === 1 ? ' release' : ' releases') + (state.day ? '' : ' in ' + label) + '.';
    $('status').textContent = msg;
  }

  function renderProvenance() {
    var p = $('provenance'); p.innerHTML = '';
    var a = state.data.agencies;
    Object.keys(a).forEach(function (k) {
      var yrs = a[k].years.map(function (y) { return y + ' retrieved ' + a[k].retrieved_at[y].slice(0, 10); }).join('; ');
      p.appendChild(el('p', { text: k + ': ' + yrs + '.' }));
    });
    p.appendChild(el('p', { text: 'Each year is imported once, around the start of the year, and refreshed by hand if an agency changes dates. This page never contacts BLS or BEA. Agency dates can change after import; check the official source link.' }));
  }

  function render() {
    $('month-label').textContent = MONTHS[state.m - 1] + ' ' + state.y;
    var evs = monthEvents();
    renderGrid(evs); renderAgenda(evs);
  }
  function shift(n) { state.m += n; if (state.m < 1) { state.m = 12; state.y--; } if (state.m > 12) { state.m = 1; state.y++; } state.day = null; render(); }

  function init(data) {
    state.data = data; var t = today(); state.y = t.y; state.m = t.m;
    var h = /^#(\d{4})-(\d{2})-(\d{2})$/.exec(location.hash); if (h) { state.y = +h[1]; state.m = +h[2]; state.day = +h[3]; }
    $('prev').addEventListener('click', function () { shift(-1); });
    $('next').addEventListener('click', function () { shift(1); });
    $('today').addEventListener('click', function () { var n = today(); state.y = n.y; state.m = n.m; state.day = null; render(); });
    $('clear-day').addEventListener('click', function () { state.day = null; render(); });
    $('covered-only').addEventListener('change', function () { state.covered = this.checked; render(); });
    Array.prototype.forEach.call(document.querySelectorAll('input[name=agency]'), function (r) { r.addEventListener('change', function () { state.agency = this.value; render(); }); });
    releaseCalendarDate.onChange(function (current, previous) {
      if (!state.day && state.y === previous.y && state.m === previous.m) { state.y = current.y; state.m = current.m; }
      render();
    });
    renderProvenance(); render();
  }

  // Published-briefing labels from releases/index.json (rewritten by every explicit Publish); the baked label is the fallback.
  // An event whose analysis_url is releases/<collection>/index.html is labelled from that collection's latest published month.
  function applyPublished() {
    if (!window.fetch) return;
    fetch(BASE + 'releases/index.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (idx) {
      if (!idx || !idx.collections || !state.data) return;
      var M = ['January','February','March','April','May','June','July','August','September','October','November','December'];
      state.data.events.forEach(function (e) {
        var m = e.covered && /^releases\/([a-z0-9-]+)\/index\.html$/.exec(e.analysis_url || ''), c = m && idx.collections[m[1]];
        // A quarterly release (releases/index.json: frequency "quarterly") prints the quarter, "2026 Q3", not the quarter-end month.
        var when = c && c.frequency === 'quarterly' ? c.latest.slice(0, 4) + ' Q' + Math.ceil(+c.latest.slice(5) / 3) : c && M[+c.latest.slice(5) - 1] + ' ' + c.latest.slice(0, 4);
        if (c && /^\d{4}-\d{2}$/.test(c.latest)) e.analysis_label = 'Latest available analysis: ' + when + ' \u00b7 Published';
      });
      render();
    }).catch(function () {});
  }
  if (window.CALENDAR_DATA) { init(window.CALENDAR_DATA); applyPublished(); }
  else fetch(DATA_URL).then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); }).then(function (d) { init(d); applyPublished(); }).catch(function () {
    $('status').textContent = 'The saved calendar could not be loaded. Run calendar/scripts/build.R to create public/calendar/assets/calendar.js.';
  });
})();
