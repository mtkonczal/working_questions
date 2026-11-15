// Month calendar from the saved calendar file. Days with releases are links; hover or focus shows them. No agency requests.
(function () {
  var host = document.getElementById('mini'); if (!host || !window.CALENDAR_DATA) { var n0 = document.getElementById('home-agenda-note'); if (n0) n0.textContent = 'The saved calendar could not be loaded. Run calendar/scripts/build.R.'; return; }
  var data = window.CALENDAR_DATA, pop = document.getElementById('mini-pop'), label = document.getElementById('mini-label');
  var MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];
  var DAYS = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
  var now = releaseCalendarDate.today(), y = now.y, m = now.m;
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function clock(t) { if (!t) return 'time not listed'; var h = +t.slice(0, 2), pm = h >= 12; h = h % 12 || 12; return h + ':' + t.slice(3) + ' ' + (pm ? 'p.m.' : 'a.m.') + ' ET'; }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; }
  var byDate = {}; data.events.forEach(function (e) { if (e.release_date) (byDate[e.release_date] = byDate[e.release_date] || []).push(e); });
  // Short cell labels, keyed by the collection in the release's analysis link (releases/<collection>/...).
  var SHORT = { jobs: 'Jobs', cpi: 'CPI', jolts: 'JOLTS', pce: 'PCE', gdp: 'GDP', eci: 'ECI' };
  function shortName(e) { var s = /releases\/([^/]+)/.exec(e.analysis_url || ''); return (s && SHORT[s[1]]) || e.display_name || e.official_title; }
  function show(a, iso) {
    var p = iso.split('-'), dow = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay();
    pop.innerHTML = ''; pop.appendChild(el('strong', '', DAYS[dow] + ', ' + MONTHS[+p[1] - 1] + ' ' + (+p[2])));
    var ul = el('ul');
    byDate[iso].forEach(function (e) {
      var li = el('li'); li.appendChild(el('span', '', e.official_title + (e.reference_period && e.official_title.indexOf(e.reference_period) < 0 ? ' · ' + e.reference_period : '')));
      li.appendChild(el('span', 't', ' ' + clock(e.release_time) + ' · ' + e.agency));
      if (e.covered) li.appendChild(el('span', 'tag', ' Covered here'));
      ul.appendChild(li);
    });
    pop.appendChild(ul); pop.hidden = false;
    var r = a.getBoundingClientRect(), w = pop.offsetWidth, h = pop.offsetHeight;
    var left = Math.max(8, Math.min(r.left + r.width / 2 - w / 2, window.innerWidth - w - 8));
    var top = r.bottom + 8; if (top + h > window.innerHeight - 8) top = Math.max(8, r.top - h - 8);
    pop.style.left = left + 'px'; pop.style.top = top + 'px';
  }
  function hide() { pop.hidden = true; }
  function render() {
    label.textContent = MONTHS[m - 1] + ' ' + y;
    var tbody = host.querySelector('tbody'); tbody.innerHTML = '';
    var first = new Date(Date.UTC(y, m - 1, 1)).getUTCDay(), n = new Date(Date.UTC(y, m, 0)).getUTCDate();
    var tr = el('tr'), i;
    for (i = 0; i < first; i++) tr.appendChild(el('td'));
    for (var d = 1; d <= n; d++) {
      if (tr.children.length === 7) { tbody.appendChild(tr); tr = el('tr'); }
      var iso = y + '-' + pad(m) + '-' + pad(d), evs = byDate[iso], td = el('td'), c;
      var isToday = now.y === y && now.m === m && now.d === d;
      if (evs) {
        var covered = evs.filter(function (e) { return e.covered; }), cov = covered.length > 0;
        c = el('a', 'd' + (isToday ? ' today' : '')); c.href = 'calendar/index.html#' + iso;
        c.appendChild(el('span', 'day-number', String(d)));
        // Covered days name their releases ("Jobs", "CPI", "ECI"...) inside the cell; other release days are underlined by CSS.
        var seen = {};
        covered.forEach(function (e) { var n = shortName(e); if (!seen[n]) { seen[n] = 1; c.appendChild(el('span', 'release-name', n)); } });
        td.className = cov ? 'covered-day' : 'release-day';
        c.setAttribute('aria-label', MONTHS[m - 1] + ' ' + d + ': ' + evs.length + (evs.length === 1 ? ' release' : ' releases') + (cov ? ', includes covered here' : ''));
        (function (a, s) { a.addEventListener('mouseenter', function () { show(a, s); }); a.addEventListener('focus', function () { show(a, s); });
          a.addEventListener('mouseleave', hide); a.addEventListener('blur', hide); })(c, iso);
      } else { c = el('span', 'd' + (isToday ? ' today' : '')); c.appendChild(el('span', 'day-number', String(d))); }
      if (isToday) td.classList.add('current-day');
      if (isToday) c.setAttribute('aria-current', 'date');
      td.appendChild(c); tr.appendChild(td);
    }
    while (tr.children.length < 7) tr.appendChild(el('td'));
    tbody.appendChild(tr); hide();
  }
  document.getElementById('mini-prev').addEventListener('click', function () { m--; if (m < 1) { m = 12; y--; } render(); });
  document.getElementById('mini-next').addEventListener('click', function () { m++; if (m > 12) { m = 1; y++; } render(); });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') hide(); });
  render();

  // List view: the next releases from today, flipped with the month view. Month view is the default.
  var calV = document.getElementById('cal-view'), listV = document.getElementById('list-view'), bc = document.getElementById('view-cal'), bl = document.getElementById('view-list');
  function renderList() {
    var todayIso = now.y + '-' + pad(now.m) + '-' + pad(now.d);
    var upcoming = data.events.filter(function (e) { return e.release_date && e.release_date >= todayIso; })
      .sort(function (a, b) { return (a.release_date + (a.release_time || '99')).localeCompare(b.release_date + (b.release_time || '99')); }).slice(0, 8);
    var ag = document.getElementById('home-agenda'); ag.replaceChildren();
    if (!upcoming.length) ag.appendChild(el('li', 'meta', 'No upcoming releases in the saved calendar.'));
    upcoming.forEach(function (e) {
      var p = e.release_date.split('-'), dow = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay(), li = el('li');
      var a = el('a', 'when', DAYS[dow].slice(0, 3) + ', ' + MONTHS[+p[1] - 1].slice(0, 3) + ' ' + (+p[2])); a.href = 'calendar/index.html#' + e.release_date;
      li.appendChild(a);
      li.appendChild(el('span', 'what', e.official_title + (e.reference_period && e.official_title.indexOf(e.reference_period) < 0 ? ' · ' + e.reference_period : '')));
      var meta = el('span', 'meta', clock(e.release_time) + ' · ' + e.agency); li.appendChild(meta);
      if (e.covered) { li.appendChild(document.createTextNode(' ')); li.appendChild(el('span', 'tag', 'Covered here')); }
      ag.appendChild(li);
    });
  }
  renderList();
  releaseCalendarDate.onChange(function (current, previous) {
    if (y === previous.y && m === previous.m) { y = current.y; m = current.m; }
    now = current; render(); renderList();
  });
  function setView(list) {
    calV.hidden = list; listV.hidden = !list; hide();
    bc.setAttribute('aria-pressed', String(!list)); bl.setAttribute('aria-pressed', String(list));
  }
  bc.addEventListener('click', function () { setView(false); });
  bl.addEventListener('click', function () { setView(true); });
})();

// Current questions. questions/index.json (written by `python3 -m editor questions ...` and by every question Publish) lists the current set in order.
// A question with a published snapshot links to questions/<slug>/index.html (the redirect to its newest snapshot); one without stays plain text.
// The questions baked into index.html stay as the fallback (file:// open, missing file, fetch failure, or an empty registry).
(function () {
  var list = document.querySelector('.question-list'); if (!list || !window.fetch) return;
  fetch('questions/index.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (idx) {
    if (!idx || !Array.isArray(idx.questions) || !Array.isArray(idx.current) || !idx.current.length) return;
    var by = {}; idx.questions.forEach(function (q) { by[q.slug] = q; });
    var items = idx.current.map(function (slug) { return by[slug]; }).filter(Boolean).map(function (q) {
      var li = document.createElement('li');
      if (q.latest && /^[a-z0-9-]+$/.test(q.slug)) {
        var a = document.createElement('a'); a.href = 'questions/' + q.slug + '/index.html'; a.textContent = q.title; li.appendChild(a);
      } else { li.textContent = q.title; }
      return li;
    });
    if (items.length) list.replaceChildren.apply(list, items);
  }).catch(function () {});
})();

// Published-briefing labels. releases/index.json is rewritten by every explicit Publish and by rebuild-site; draft autosaves never touch it.
// Each live release row links to releases/<collection>/index.html (the directory of editions) and is labelled from that collection's latest month.
// The baked labels in index.html stay as the fallback (file:// open, missing file, fetch failure).
(function () {
  var rows = document.querySelectorAll('.releases li.live'); if (!rows.length || !window.fetch) return;
  fetch('releases/index.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (idx) {
    if (!idx || !idx.collections) return;
    var M = ['January','February','March','April','May','June','July','August','September','October','November','December'];
    rows.forEach(function (li) {
      var a = li.querySelector('a'), el = li.querySelector('.status'), m = a && /^releases\/([a-z0-9-]+)\/index\.html$/.exec(a.getAttribute('href') || '');
      var c = m && idx.collections[m[1]];
      if (!c || !el || !/^\d{4}-\d{2}$/.test(c.latest)) return;
      // A quarterly release (releases/index.json: frequency "quarterly") prints the quarter, "2026 Q3", not the quarter-end month.
      var when = c.frequency === 'quarterly' ? c.latest.slice(0, 4) + ' Q' + Math.ceil(+c.latest.slice(5) / 3) : M[+c.latest.slice(5) - 1] + ' ' + c.latest.slice(0, 4);
      el.textContent = when + ' data \u00b7 Published briefing';
    });
  }).catch(function () {});
})();

// Keep the labels stationary while the two arrowheads circulate on a shared path.
(function () {
  var svg = document.getElementById('lab-circuit'), toggle = document.getElementById('circuit-toggle');
  if (!svg || !toggle || typeof svg.pauseAnimations !== 'function') return;
  var preference = window.matchMedia('(prefers-reduced-motion: reduce)');
  function setPlaying(playing) {
    if (playing) {
      svg.setAttribute('data-motion', '');
      svg.unpauseAnimations();
    } else {
      svg.pauseAnimations();
    }
    toggle.textContent = playing ? 'Pause animation' : 'Play animation';
  }
  function applyPreference() {
    if (preference.matches) svg.removeAttribute('data-motion');
    setPlaying(!preference.matches);
  }
  applyPreference();
  toggle.hidden = false;
  toggle.addEventListener('click', function () { setPlaying(svg.animationsPaused()); });
  preference.addEventListener('change', applyPreference);
})();
