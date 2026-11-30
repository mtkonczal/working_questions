// Shared by the calendar and the release status block below.
// releasesIndex: releases/index.json, fetched once (rewritten by every explicit Publish and by rebuild-site; draft autosaves never touch it).
// Resolves null on any failure (file:// open, missing file), and both blocks fall back to what the page can show without it.
// releases/index.js (window.RELEASES_INDEX, same data) is the fallback, so file:// opens show the same status as the served site.
var releasesIndex = window.fetch && window.Promise
  ? fetch('releases/index.json').then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; })
      .then(function (j) { return j || window.RELEASES_INDEX || null; })
  : { then: function (f) { f(window.RELEASES_INDEX || null); } };
var WQ = (function () {
  var MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];
  var ORD = { '1st': 1, first: 1, '2nd': 2, second: 2, '3rd': 3, third: 3, '4th': 4, fourth: 4 };
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function collectionOf(url) { var s = /^releases\/([a-z0-9-]+)\//.exec(url || ''); return s && s[1]; }
  // The calendar writes quarters both ways ("3rd Quarter 2026" for GDP, "Third Quarter 2026" for ECI).
  function quarter(e) { var q = /^(\S+) Quarter (\d{4})$/i.exec(e.reference_period || ''); var n = q && ORD[q[1].toLowerCase()]; return n ? { y: q[2], q: n } : null; }
  // The edition folder an event's briefing lives in: "October 2026" -> 2026-10; a quarter -> its quarter-end month, as releases/index.json stores it.
  function editionKey(e) {
    var q = quarter(e); if (q) return q.y + '-' + pad(q.q * 3);
    var m = /^([A-Z][a-z]+) (\d{4})$/.exec(e.reference_period || ''), i = m ? MONTHS.indexOf(m[1]) : -1;
    return i >= 0 ? m[2] + '-' + pad(i + 1) : null;
  }
  // "3rd Quarter 2026" -> "2026 Q3"; monthly periods pass through.
  function periodLabel(e) { var q = quarter(e); return q ? q.y + ' Q' + q.q : (e.reference_period || ''); }
  // The posted briefing for a covered event, or null. Posted means the release is out, the collection has that period's edition, and, when that
  // edition is the latest, it was published after the release (a GDP quarter's edition exists from the advance estimate, before the second
  // estimate is written up). An older edition is taken as posted. A republish moves last_published_at, which can only turn a release "posted".
  function briefingFor(e, idx) {
    var c = collectionOf(e.analysis_url), k = editionKey(e), col = c && idx && idx.collections && idx.collections[c];
    if (!col || !k || !Array.isArray(col.months) || col.months.indexOf(k) < 0) return null;
    var start = Date.parse(e.starts_at_utc || ''); if (isNaN(start) || start > Date.now()) return null;
    if (k === col.latest && !(Date.parse(col.last_published_at || '') >= start)) return null;
    return 'releases/' + c + '/' + k + '/index.html';
  }
  // Public names come from the Monthly data rows, so the calendar, the status block and the rows say the same thing.
  var names = {};
  Array.prototype.forEach.call(document.querySelectorAll('.releases a'), function (a) { var c = /^releases\/([a-z0-9-]+)\/index\.html$/.exec(a.getAttribute('href') || ''); if (c) names[c[1]] = a.textContent.trim(); });
  function nameOf(e) { var c = collectionOf(e.analysis_url); return (c && names[c]) || e.display_name || e.official_title; }
  return { MONTHS: MONTHS, pad: pad, collectionOf: collectionOf, editionKey: editionKey, periodLabel: periodLabel, briefingFor: briefingFor, names: names, nameOf: nameOf };
})();

// Month calendar from the saved calendar file. No agency requests.
// Every covered day has the same navy fill. A day with one covered release whose briefing is posted links straight to that edition;
// every other release day links to the full calendar.
// Mouse and keyboard: hover or focus shows the day's releases. Touch: the first tap pins them (with links), a second tap follows the cell's link.
(function () {
  var host = document.getElementById('mini'), note = document.getElementById('home-agenda-note');
  if (!host || !window.CALENDAR_DATA) {
    if (note) { note.hidden = false; note.innerHTML = 'The release calendar is not available right now. <a href="calendar/index.html">Open the full calendar</a>.'; }
    var key0 = document.getElementById('cal-key'); if (key0) key0.hidden = true;
    return;
  }
  var data = window.CALENDAR_DATA, pop = document.getElementById('mini-pop'), label = document.getElementById('mini-label');
  var todayBtn = document.getElementById('mini-today');
  var MONTHS = WQ.MONTHS, pad = WQ.pad;
  var DAYS = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
  var now = releaseCalendarDate.today(), y = now.y, m = now.m;
  var idx = null;   // releases/index.json once loaded; until then (or if it fails) covered days link to the calendar
  var pinned = null, lastPointer = 'mouse';
  function clock(t) { if (!t) return 'time not listed'; var h = +t.slice(0, 2), pm = h >= 12; h = h % 12 || 12; return h + ':' + t.slice(3) + ' ' + (pm ? 'p.m.' : 'a.m.') + ' ET'; }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; }
  var byDate = {}; data.events.forEach(function (e) { if (e.release_date) (byDate[e.release_date] = byDate[e.release_date] || []).push(e); });
  // Short cell labels, keyed by the collection in the release's analysis link (releases/<collection>/...).
  var SHORT = { jobs: 'Jobs', cpi: 'CPI', jolts: 'JOLTS', pce: 'PCE', gdp: 'GDP', eci: 'ECI' };
  function shortName(e) { var c = WQ.collectionOf(e.analysis_url); return (c && SHORT[c]) || e.display_name || e.official_title; }
  function title(e) { return e.official_title + (e.reference_period && e.official_title.indexOf(e.reference_period) < 0 ? ' · ' + e.reference_period : ''); }

  function show(a, iso, pin) {
    var p = iso.split('-'), dow = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay(), heading = DAYS[dow] + ', ' + MONTHS[+p[1] - 1] + ' ' + (+p[2]);
    pop.innerHTML = ''; pop.appendChild(el('strong', '', heading));
    var ul = el('ul');
    byDate[iso].forEach(function (e) {
      var li = el('li'); li.appendChild(el('span', '', title(e)));
      li.appendChild(el('span', 't', ' ' + clock(e.release_time) + ' · ' + e.agency));
      if (e.covered) {
        var href = idx && WQ.briefingFor(e, idx);
        if (href && pin) { var link = el('a', 'tag', 'Read the briefing'); link.href = href; li.appendChild(document.createTextNode(' ')); li.appendChild(link); }
        else li.appendChild(el('span', 'tag', href ? ' Briefing posted' : ' Covered here'));
      }
      ul.appendChild(li);
    });
    pop.appendChild(ul);
    if (pin) { var more = el('a', 'more', 'Open in full calendar'); more.href = 'calendar/index.html#' + iso; pop.appendChild(more); }
    // Hover and focus show a tooltip; a pinned touch view holds links, so it is a small non-modal dialog instead.
    pinned = pin ? a : null; pop.classList.toggle('pinned', !!pin);
    pop.setAttribute('role', pin ? 'dialog' : 'tooltip');
    if (pin) pop.setAttribute('aria-label', heading); else pop.removeAttribute('aria-label');
    pop.hidden = false;
    var r = a.getBoundingClientRect(), w = pop.offsetWidth, h = pop.offsetHeight;
    var left = Math.max(8, Math.min(r.left + r.width / 2 - w / 2, window.innerWidth - w - 8));
    var top = r.bottom + 8; if (top + h > window.innerHeight - 8) top = Math.max(8, r.top - h - 8);
    pop.style.left = left + 'px'; pop.style.top = top + 'px';
  }
  function hide(force) { if (pinned && !force) return; pinned = null; pop.hidden = true; pop.classList.remove('pinned'); }

  function dayLink(evs, iso, d) {
    var covered = evs.filter(function (e) { return e.covered; }), others = evs.length - covered.length;
    var posted = idx ? covered.map(function (e) { return WQ.briefingFor(e, idx); }) : [];
    var href = covered.length === 1 && posted[0] ? posted[0] : 'calendar/index.html#' + iso;
    var parts = covered.map(function (e, i) { return WQ.nameOf(e) + (posted[i] ? ', briefing posted' : ', covered here'); });
    if (others) parts.push(others + (others === 1 ? ' other release' : ' other releases'));
    return { href: href, covered: covered,
      label: MONTHS[m - 1] + ' ' + d + ': ' + parts.join('; ') + (href.indexOf('calendar/') === 0 ? '. Opens the full calendar.' : '. Opens the briefing.') };
  }

  function render() {
    label.textContent = MONTHS[m - 1] + ' ' + y;
    if (todayBtn) todayBtn.disabled = y === now.y && m === now.m;
    var tbody = host.querySelector('tbody'); tbody.innerHTML = '';
    var first = new Date(Date.UTC(y, m - 1, 1)).getUTCDay(), n = new Date(Date.UTC(y, m, 0)).getUTCDate();
    var tr = el('tr'), i;
    for (i = 0; i < first; i++) tr.appendChild(el('td'));
    for (var d = 1; d <= n; d++) {
      if (tr.children.length === 7) { tbody.appendChild(tr); tr = el('tr'); }
      var iso = y + '-' + pad(m) + '-' + pad(d), evs = byDate[iso], td = el('td'), c;
      var isToday = now.y === y && now.m === m && now.d === d;
      if (evs) {
        var info = dayLink(evs, iso, d);
        c = el('a', 'd' + (isToday ? ' today' : '')); c.href = info.href;
        c.appendChild(el('span', 'day-number', String(d)));
        // Covered days name their releases ("Jobs", "CPI", "ECI"...) inside the cell; other release days are underlined by CSS.
        var seen = {};
        info.covered.forEach(function (e) { var s = shortName(e); if (!seen[s]) { seen[s] = 1; c.appendChild(el('span', 'release-name', s)); } });
        td.className = info.covered.length ? 'covered-day' : 'release-day';
        c.setAttribute('aria-label', info.label);
        (function (a, s) {
          a.addEventListener('mouseenter', function () { if (!pinned) show(a, s); });
          a.addEventListener('focus', function () { if (!pinned) show(a, s); });
          a.addEventListener('mouseleave', function () { hide(); });
          a.addEventListener('blur', function () { hide(); });
          a.addEventListener('click', function (ev) {
            if (lastPointer !== 'touch' && lastPointer !== 'pen') return;
            if (pinned === a) return;   // second tap follows the link
            ev.preventDefault(); show(a, s, true);
          });
        })(c, iso);
      } else { c = el('span', 'd' + (isToday ? ' today' : '')); c.appendChild(el('span', 'day-number', String(d))); }
      if (isToday) td.classList.add('current-day');
      if (isToday) c.setAttribute('aria-current', 'date');
      td.appendChild(c); tr.appendChild(td);
    }
    while (tr.children.length < 7) tr.appendChild(el('td'));
    tbody.appendChild(tr); hide(true);
  }
  host.addEventListener('pointerdown', function (e) { lastPointer = e.pointerType || 'mouse'; }, true);
  document.addEventListener('pointerdown', function (e) { if (pinned && !pop.contains(e.target) && !pinned.contains(e.target)) hide(true); });
  window.addEventListener('scroll', function () { hide(true); }, { passive: true });
  document.getElementById('mini-prev').addEventListener('click', function () { m--; if (m < 1) { m = 12; y--; } render(); renderList(true); });
  document.getElementById('mini-next').addEventListener('click', function () { m++; if (m > 12) { m = 1; y++; } render(); renderList(true); });
  if (todayBtn) todayBtn.addEventListener('click', function () { y = now.y; m = now.m; render(); renderList(true); });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') hide(true); });
  render();
  releasesIndex.then(function (loaded) {
    if (!loaded || !loaded.collections) return;
    idx = loaded;
    render();
    renderList();
  });

  // List view: paginated releases for the selected month, sharing the month navigation with Calendar view.
  var calV = document.getElementById('cal-view'), listV = document.getElementById('list-view'), bc = document.getElementById('view-cal'), bl = document.getElementById('view-list');
  var listLabel = document.getElementById('list-label'), listRange = document.getElementById('list-range'), listPager = document.getElementById('list-pager');
  var PAGE_SIZE = 6, listPage = 1;
  function defaultListPage(monthEvents, totalPages) {
    if (y !== now.y || m !== now.m || !monthEvents.length) return 1;
    var todayIso = now.y + '-' + pad(now.m) + '-' + pad(now.d);
    for (var i = 0; i < monthEvents.length; i++) {
      if (monthEvents[i].release_date >= todayIso) return Math.floor(i / PAGE_SIZE) + 1;
    }
    return totalPages;
  }
  function renderList(resetPage) {
    var prefix = y + '-' + pad(m) + '-';
    var todayIso = now.y + '-' + pad(now.m) + '-' + pad(now.d);
    var monthEvents = data.events.filter(function (e) { return e.release_date && e.release_date.indexOf(prefix) === 0; })
      .sort(function (a, b) { return (a.release_date + (a.release_time || '99')).localeCompare(b.release_date + (b.release_time || '99')); });
    var total = monthEvents.length, totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));
    if (resetPage) listPage = defaultListPage(monthEvents, totalPages);
    if (listPage > totalPages) listPage = totalPages;
    if (listPage < 1) listPage = 1;
    if (listLabel) listLabel.textContent = MONTHS[m - 1] + ' ' + y;
    var start = (listPage - 1) * PAGE_SIZE, end = Math.min(start + PAGE_SIZE, total);
    if (listRange) listRange.textContent = total ? (start + 1) + '–' + end + ' of ' + total : '';
    var ag = document.getElementById('home-agenda'); ag.replaceChildren();
    if (!total) {
      ag.appendChild(el('li', 'meta', 'No releases in the saved calendar for this month.'));
    } else {
      monthEvents.slice(start, end).forEach(function (e) {
        var p = e.release_date.split('-'), dow = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay();
        var li = el('li', e.release_date === todayIso ? 'is-today' : '');
        var href = e.covered && idx && WQ.briefingFor(e, idx);
        var a = el('a', 'when', DAYS[dow].slice(0, 3) + ', ' + MONTHS[+p[1] - 1].slice(0, 3) + ' ' + (+p[2]) + (e.release_date === todayIso ? ' (Today)' : ''));
        a.href = href || ('calendar/index.html#' + e.release_date);
        li.appendChild(a);
        li.appendChild(el('span', 'what', e.official_title + (e.reference_period && e.official_title.indexOf(e.reference_period) < 0 ? ' · ' + e.reference_period : '')));
        var meta = el('span', 'meta', clock(e.release_time) + ' · ' + e.agency); li.appendChild(meta);
        if (e.covered) { li.appendChild(document.createTextNode(' ')); li.appendChild(el('span', 'tag', href ? 'Briefing posted' : 'Covered here')); }
        ag.appendChild(li);
      });
    }
    if (listPager) {
      listPager.replaceChildren();
      listPager.hidden = totalPages <= 1;
      if (totalPages > 1) {
        var prevBtn = el('button', 'pager-step', 'Previous'); prevBtn.type = 'button'; prevBtn.disabled = listPage <= 1; prevBtn.setAttribute('aria-label', 'Previous page');
        prevBtn.addEventListener('click', function () { if (listPage > 1) { listPage--; renderList(); } });
        listPager.appendChild(prevBtn);
        var nums = el('div', 'pager-pages');
        for (var pIdx = 1; pIdx <= totalPages; pIdx++) {
          (function (n) {
            var btn = el('button', 'pager-num', String(n)); btn.type = 'button'; btn.setAttribute('aria-label', 'Page ' + n);
            if (n === listPage) btn.setAttribute('aria-current', 'page');
            btn.addEventListener('click', function () { if (listPage !== n) { listPage = n; renderList(); } });
            nums.appendChild(btn);
          })(pIdx);
        }
        listPager.appendChild(nums);
        var nextBtn = el('button', 'pager-step', 'Next'); nextBtn.type = 'button'; nextBtn.disabled = listPage >= totalPages; nextBtn.setAttribute('aria-label', 'Next page');
        nextBtn.addEventListener('click', function () { if (listPage < totalPages) { listPage++; renderList(); } });
        listPager.appendChild(nextBtn);
      }
    }
  }
  renderList(true);
  releaseCalendarDate.onChange(function (current, previous) {
    if (y === previous.y && m === previous.m) { y = current.y; m = current.m; }
    now = current; render(); renderList(true);
  });
  function setView(list) {
    if (list) renderList(true);
    calV.hidden = list; listV.hidden = !list; hide(true);
    bc.setAttribute('aria-pressed', String(!list)); bl.setAttribute('aria-pressed', String(list));
  }
  bc.addEventListener('click', function () { setView(false); });
  bl.addEventListener('click', function () { setView(true); });
})();

// Current questions. questions/index.json (written by `python3 -m editor questions ...` and by every question Publish) lists the current set in order.
// A question with a published snapshot links to questions/<slug>/index.html (the redirect to its newest snapshot); one without stays plain text.
// The questions baked into index.html stay as the fallback (file:// open, missing file, fetch failure, or an empty registry).
(function () {
  var list = document.querySelector('.question-list'); if (!list) return;
  function enableArchive() {
    const dialog = document.querySelector('#archive');
    const fallback = document.querySelector('#archive-fallback');
    if (!dialog?.showModal || !fallback) return;
    let catalog = Array.from(list.children, item => ({
      title: (item.querySelector('.t') || item.querySelector('a') || item).textContent.trim(), href: item.querySelector('a')?.getAttribute('href'),
      answer: item.querySelector('.ans')?.textContent.trim()
    }));
    const query = document.querySelector('#query');
    const browse = document.querySelector('#browse');
    const clear = document.querySelector('#clear');
    const results = document.querySelector('.results');
    const dateFormat = new Intl.DateTimeFormat('en-US', {month:'short', day:'numeric', year:'numeric', timeZone:'UTC'});
    function render() {
      const words = query.value.toLowerCase().trim().split(/\s+/);
      const matches = catalog.filter(q => words.every(word => [q.title,q.slug,q.summary,q.answer].join(' ').toLowerCase().includes(word)));
      document.querySelector('#count').textContent = matches.length ? matches.length + (matches.length === 1 ? ' question' : ' questions') : 'No matching questions';
      const list = document.querySelector('#matches');
      list.replaceChildren();
      for (const q of matches) {
        const item = document.createElement('li');
        const row = document.createElement(q.href ? 'a' : 'div');
        row.className = 'result';
        if (q.href) row.href = q.href;
        const title = document.createElement('strong');
        title.textContent = q.title;
        const meta = document.createElement('small');
        meta.textContent = q.date ? dateFormat.format(new Date(q.date)) : (q.href ? 'Published briefing' : 'No published briefing');
        row.append(title);
        if (q.answer) {
          // Same reveal as the homepage list: the answer opens on hover or focus (home.css); hidden on touch screens.
          const answer = document.createElement('div'), text = document.createElement('span');
          answer.className = 'answer';
          text.textContent = q.answer;
          answer.append(text);
          row.append(answer);
        }
        row.append(meta);
        item.append(row);
        list.append(item);
      }
      clear.hidden = !query.value;
      document.querySelector('#empty').hidden = matches.length > 0;
      results.scrollTop = 0;
    }
    function openArchive() {
      query.value = '';
      render();
      dialog.showModal();
      query.focus();
    }
    browse.onclick = openArchive;
    query.oninput = event => { if (!event.isComposing) render(); };
    query.oncompositionend = render;
    clear.onclick = () => { query.value = ''; render(); query.focus(); };
    document.querySelector('#dismiss').onclick = () => dialog.close();
    dialog.addEventListener('click', event => {
      const rect = dialog.getBoundingClientRect();
      if (event.target === dialog && (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom)) dialog.close();
    });
    browse.hidden = false;
    document.querySelector('.past-questions').hidden = true;
    fallback.hidden = false;
    return function updateArchive(questions) {
      catalog = questions.filter(q => q.latest || q.href || q.status !== "draft").sort((a, b) =>
        (b.latest || '').localeCompare(a.latest || '') ||
        (b.last_published_at || '').localeCompare(a.last_published_at || '')
      ).map(q => ({ ...q, date: q.latest, href: q.href || (q.latest && /^[a-z0-9-]+$/.test(q.slug)
        ? 'questions/' + q.slug + '/index.html' : null) }));
      fallback.hidden = true;
      if (dialog.open) render();
    };
  }
  const updateArchive = enableArchive();
  // questions/index.js carries the same data as index.json, so the full list is available even from file:// where fetch fails.
  if (updateArchive && window.QUESTIONS_INDEX && Array.isArray(window.QUESTIONS_INDEX.questions) && window.QUESTIONS_INDEX.questions.length) updateArchive(window.QUESTIONS_INDEX.questions);
  if (!window.fetch) return;
  fetch('questions/index.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (idx) {
    if (!idx || !Array.isArray(idx.questions)) return;
    if (updateArchive && idx.questions.length) updateArchive(idx.questions);
    if (!Array.isArray(idx.current) || !idx.current.length) return;
    var by = {}; idx.questions.forEach(function (q) { by[q.slug] = q; });
    var items = idx.current.map(function (slug) { return by[slug]; }).filter(Boolean).map(function (q) {
      var li = document.createElement('li'); li.className = 'q';
      var t = document.createElement('span'); t.className = 't'; t.textContent = q.title;
      if (q.href || (q.latest && /^[a-z0-9-]+$/.test(q.slug))) {
        var a = document.createElement('a'); a.href = q.href || ('questions/' + q.slug + '/index.html'); a.appendChild(t); li.appendChild(a);
      } else { li.appendChild(t); }
      if (q.answer) { var p = document.createElement('p'); p.className = 'ans'; var s = document.createElement('span'); s.textContent = q.answer; p.appendChild(s); li.appendChild(p); }
      return li;
    });
    if (items.length) list.replaceChildren.apply(list, items);
  }).catch(function () {});
})();

// Release status: the desk under the masthead and the label on each Monthly data row.
// Two sources, both already on the page's load path:
//  - CALENDAR_DATA (calendar/assets/calendar.js): covered events carry analysis_url releases/<collection>/..., which gives each row its next date
//    and the desk its "Next release" (the earliest covered event whose start time has not passed).
//  - releasesIndex (releases/index.json): latest month and last_published_at per collection. last_published_at is the newest edition's publish
//    time, so a republish moves it ("Updated", not "First posted").
// Fallbacks: no calendar file drops the next dates; a failed fetch (file:// open, missing file) keeps the baked row labels and drops "Latest briefing".
// The block re-renders every minute, so a tab left open on release morning rolls "Today, 8:30 a.m. ET" over to the next release once it is out.
(function () {
  var desk = document.getElementById('desk'), nextItem = document.getElementById('desk-next'), latestItem = document.getElementById('desk-latest');
  var cal = window.CALENDAR_DATA, zone = (cal && cal.timezone) || 'America/New_York', events = cal && Array.isArray(cal.events) ? cal.events : [];
  var M = WQ.MONTHS, pad = WQ.pad, D = ['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
  var zoned = new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' });
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; }
  function clock(t) { if (!t) return ''; var h = +t.slice(0, 2), pm = h >= 12; h = h % 12 || 12; return h + ':' + t.slice(3) + ' ' + (pm ? 'p.m.' : 'a.m.') + ' ET'; }
  function quarterOrMonth(c) {
    // A quarterly release (frequency "quarterly") prints the quarter, "2026 Q3", not the quarter-end month.
    return c.frequency === 'quarterly' ? c.latest.slice(0, 4) + ' Q' + Math.ceil(+c.latest.slice(5) / 3) : M[+c.latest.slice(5) - 1] + ' ' + c.latest.slice(0, 4);
  }
  // Rows keyed by collection, with the label baked into index.html kept as the fallback text.
  var rows = {};
  Array.prototype.forEach.call(document.querySelectorAll('.releases li.live'), function (li) {
    var a = li.querySelector('a'), s = li.querySelector('.status'), c = a && /^releases\/([a-z0-9-]+)\/index\.html$/.exec(a.getAttribute('href') || '');
    if (c && s) rows[c[1]] = { status: s, baked: s.textContent.trim() };
  });
  var idx;   // undefined while releases/index.json loads, null if it failed

  function render() {
    var nowMs = Date.now(), todayIso = zoned.format(new Date(nowMs)), thisYear = +todayIso.slice(0, 4);
    var tomorrowIso = new Date(Date.UTC(thisYear, +todayIso.slice(5, 7) - 1, +todayIso.slice(8) + 1)).toISOString().slice(0, 10);
    // Calendar-day label in the schedule's zone: "Nov 25", with the year only when it is not this year.
    function day(isoDate) { var p = isoDate.split('-'); return M[+p[1] - 1].slice(0, 3) + ' ' + (+p[2]) + (+p[0] !== thisYear ? ', ' + p[0] : ''); }
    // A UTC timestamp as the calendar day it falls on in the schedule's zone (a 9 p.m. ET publish is that day, not the next UTC day).
    function dayOf(stamp) { var t = new Date(stamp); if (isNaN(t)) return null; var d = zoned.format(t); return d === todayIso ? 'today' : day(d); }

    // Upcoming covered events, earliest first. Start time decides "upcoming", so a release drops off the desk once it is out.
    var upcoming = events.filter(function (e) {
      if (!e.covered || !e.release_date) return false;
      var t = Date.parse(e.starts_at_utc || '');
      return isNaN(t) ? e.release_date >= todayIso : t > nowMs;
    }).sort(function (a, b) { return (a.starts_at_utc || a.release_date).localeCompare(b.starts_at_utc || b.release_date); });
    var nextFor = {};
    upcoming.forEach(function (e) { var c = WQ.collectionOf(e.analysis_url); if (c && !nextFor[c]) nextFor[c] = e; });

    var hasNext = false;
    if (nextItem && upcoming.length) {
      var first = upcoming[0], sameTime = upcoming.filter(function (e) { return e.release_date === first.release_date && e.release_time === first.release_time; });
      var p = first.release_date.split('-'), dow = D[new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay()];
      var label = first.release_date === todayIso ? 'Today' : first.release_date === tomorrowIso ? 'Tomorrow, ' + day(first.release_date) : dow + ', ' + day(first.release_date);
      var dd = nextItem.querySelector('dd'); dd.replaceChildren();
      var when = el('a', 'desk-when', label + (first.release_time ? ', ' + clock(first.release_time) : ''));
      when.href = 'calendar/index.html#' + first.release_date; dd.appendChild(when);
      dd.appendChild(document.createTextNode(sameTime.map(function (e) {
        return WQ.nameOf(e) + ', ' + WQ.periodLabel(e) + (e.estimate_stage ? ' (' + e.estimate_stage + ' estimate)' : '');
      }).join(' and ')));
      hasNext = true;
    }
    if (nextItem) nextItem.hidden = !hasNext;

    // Rows wait for the index (or its failure) so the baked label is not briefly followed by a next date and then replaced.
    var newest = null;
    if (idx !== undefined) Object.keys(rows).forEach(function (key) {
      var row = rows[key], c = idx && idx.collections && idx.collections[key], bits = [];
      if (c && /^\d{4}-\d{2}$/.test(c.latest)) {
        bits.push(quarterOrMonth(c) + ' data');
        var up = c.last_published_at && dayOf(c.last_published_at);
        if (up) bits.push('Updated ' + up);
        if (up && (!newest || c.last_published_at > newest.c.last_published_at)) newest = { key: key, c: c };
      } else bits.push(row.baked);
      if (nextFor[key]) bits.push('Next ' + (nextFor[key].release_date === todayIso ? 'today' : day(nextFor[key].release_date)));
      // Each segment wraps as a unit, so a narrow box breaks at the dots, not inside "Next Dec 4".
      row.status.replaceChildren();
      bits.forEach(function (b, i) { if (i) row.status.appendChild(document.createTextNode(' · ')); row.status.appendChild(el('span', 'seg', b)); });
    });
    if (latestItem && newest) {
      var ld = latestItem.querySelector('dd'); ld.replaceChildren();
      ld.appendChild(el('span', 'desk-when', 'Updated ' + dayOf(newest.c.last_published_at)));
      var a = el('a', '', WQ.names[newest.key] || newest.c.title); a.href = 'releases/' + newest.key + '/index.html';
      ld.appendChild(a); ld.appendChild(document.createTextNode(', ' + quarterOrMonth(newest.c) + ' data'));
    }
    if (latestItem) latestItem.hidden = !newest;
    if (desk) desk.hidden = !(hasNext || newest);
  }

  render();
  releasesIndex.then(function (loaded) { idx = loaded && loaded.collections ? loaded : null; render(); });
  window.setInterval(render, 60000);
  document.addEventListener('visibilitychange', function () { if (!document.hidden) render(); });
})();

// Animated homepage previews (Labor Market + GDP & GDI) share one Pause/Play motion toggle and honor prefers-reduced-motion.
(function () {
  const images = Array.from(document.querySelectorAll('.viz-preview[data-animated-src]'));
  const toggle = document.getElementById('viz-motion');
  if (!images.length || !toggle) return;
  const statics = images.map(img => img.getAttribute('src'));
  const preference = matchMedia('(prefers-reduced-motion: reduce)');
  let playing = !preference.matches;
  function setMotion(next) {
    playing = next;
    images.forEach((img, i) => { img.src = playing ? img.dataset.animatedSrc : statics[i]; });
    toggle.textContent = playing ? 'Pause motion' : 'Play motion';
  }
  setMotion(playing);
  toggle.hidden = false;
  toggle.onclick = () => setMotion(!playing);
  preference.addEventListener('change', () => setMotion(!preference.matches));
})();
