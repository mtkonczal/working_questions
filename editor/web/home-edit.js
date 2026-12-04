// In-page text editing for the homepage, loaded only by the local editor's /home-edit route (never by public/index.html).
// Two kinds of editable text:
//   [data-wq-edit="<key>"]  static text, tagged by the server; saved into public/index.html (PUT /api/home-edit/text).
//   question titles and answers in the list home.js draws; saved to the question's story front matter (PUT /api/home-edit/question),
//   because that is what the editor regenerates the list from. Editing them in the HTML would be overwritten on the next sync.
// A field saves when it loses focus. Enter saves, Escape restores the text it had when focused.
(function () {
  'use strict';
  var root = document.documentElement, editing = true, registry = [], editViews = {};   // editViews: page route -> page id
  function norm(s) { return String(s || '').replace(/\s+/g, ' ').trim(); }

  // ---- toolbar
  var bar = document.createElement('div');
  bar.className = 'wq-bar'; bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Homepage editing');
  bar.innerHTML = '<span class="wq-bar-title">Homepage edit view</span>' +
    '<button type="button" class="wq-toggle" aria-pressed="true">Editing on</button>' +
    '<a href="/#homepage">Choose and order questions</a>' +
    '<span class="wq-status" role="status" aria-live="polite">Click any text to edit it. It saves when you click away.</span>';
  document.body.appendChild(bar);
  var statusEl = bar.querySelector('.wq-status'), toggle = bar.querySelector('.wq-toggle');
  function status(msg, isError) { statusEl.textContent = msg; statusEl.classList.toggle('wq-error', !!isError); }

  // ---- which elements are editable
  function questionSlug(li) {
    var a = li.querySelector('a'), href = a ? a.getAttribute('href') || '' : '';
    var m = /^questions\/([a-z0-9-]+)\//.exec(href);
    if (m) return m[1];
    var t = li.querySelector('.t'), title = t ? norm(t.dataset.prev || t.textContent) : '';
    var hit = registry.filter(function (e) { return (e.href && e.href === href) || norm(e.title) === title; })[0];
    return hit ? hit.slug : null;
  }
  function decorateQuestions() {
    Array.prototype.forEach.call(document.querySelectorAll('.question-list li'), function (li) {
      var t = li.querySelector('.t');
      if (!t || t.dataset.qField) return;
      var slug = questionSlug(li);
      if (!slug) return;
      t.dataset.qSlug = slug; t.dataset.qField = 'title';
      var ans = li.querySelector('.ans span');
      if (!ans) {                                   // no answer yet: an empty field to add one (hidden when editing is off)
        var p = document.createElement('p'); p.className = 'ans wq-added-ans';
        ans = document.createElement('span'); p.appendChild(ans); li.appendChild(p);
      }
      ans.dataset.qSlug = slug; ans.dataset.qField = 'answer';
    });
    apply();
  }
  function fields() { return document.querySelectorAll('[data-wq-edit], [data-q-field]'); }
  function apply() {
    root.classList.toggle('wq-editing', editing);
    Array.prototype.forEach.call(fields(), function (el) {
      if (!('prev' in el.dataset)) el.dataset.prev = norm(el.textContent);
      if (editing) {
        el.setAttribute('contenteditable', 'plaintext-only');
        if (el.contentEditable !== 'plaintext-only') el.setAttribute('contenteditable', 'true');
        el.setAttribute('spellcheck', 'true');
      } else {
        el.removeAttribute('contenteditable');
      }
    });
  }

  // ---- saving
  function save(el) {
    var text = norm(el.textContent), prev = el.dataset.prev;
    if (text === prev) { el.textContent = prev; return; }
    var url, body, label;
    if (el.dataset.qField) {
      url = '/api/home-edit/question';
      body = { slug: el.dataset.qSlug, field: el.dataset.qField, previous: prev, text: text };
      label = 'question ' + el.dataset.qField;
    } else {
      url = '/api/home-edit/text';
      body = { key: +el.dataset.wqEdit, previous: prev, text: text };
      label = '“' + (text.length > 40 ? text.slice(0, 40) + '…' : text) + '”';
    }
    el.classList.add('wq-saving'); el.classList.remove('wq-failed');
    status('Saving ' + label + '…');
    fetch(url, { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      .then(function (r) { return r.json().then(function (j) { return { ok: r.ok, code: r.status, j: j }; }); })
      .then(function (res) {
        el.classList.remove('wq-saving');
        if (!res.ok) throw new Error((res.j && res.j.error) || ('Save failed (' + res.code + ')'));
        el.dataset.prev = norm(res.j.text); el.textContent = el.dataset.prev;
        status('Saved ' + label + '.');
      })
      .catch(function (e) {
        el.classList.remove('wq-saving'); el.classList.add('wq-failed');
        status('Not saved: ' + e.message + ' Press Escape in the field to restore the saved text.', true);
      });
  }
  document.addEventListener('focusin', function (e) {
    var el = e.target.closest && e.target.closest('[data-wq-edit], [data-q-field]');
    if (el && editing) el.dataset.focusText = el.textContent;
  });
  document.addEventListener('focusout', function (e) {
    var el = e.target.closest && e.target.closest('[data-wq-edit], [data-q-field]');
    if (el && editing) save(el);
  });
  document.addEventListener('keydown', function (e) {
    var el = e.target.closest && e.target.closest('[contenteditable]');
    if (!el) return;
    if (e.key === 'Enter') { e.preventDefault(); el.blur(); }
    if (e.key === 'Escape') {
      e.preventDefault(); e.stopPropagation();
      el.textContent = el.classList.contains('wq-failed') ? el.dataset.prev : el.dataset.focusText;
      el.classList.remove('wq-failed'); el.blur(); status('Restored.');
    }
  }, true);
  document.addEventListener('paste', function (e) {   // plain text only, also where plaintext-only is unsupported
    var el = e.target.closest && e.target.closest('[contenteditable]');
    if (!el) return;
    e.preventDefault();
    document.execCommand('insertText', false, norm((e.clipboardData || window.clipboardData).getData('text')));
  });
  // With editing off, a question or release link opens that page's draft in its edit view (/edit/<page-id>) instead of the published page.
  function editViewFor(a) {
    var m = /^((?:questions|releases)\/[a-z0-9-]+)\/(?:index\.html)?$/.exec(a.getAttribute('href') || '');
    return m && editViews[m[1]] ? '/edit/' + editViews[m[1]] : null;
  }
  // While editing, a link that holds editable text does not navigate, so clicking places the cursor instead.
  document.addEventListener('click', function (e) {
    var a = e.target.closest && e.target.closest('a');
    if (!editing) {
      var to = a && !bar.contains(a) && editViewFor(a);
      if (to && !e.metaKey && !e.ctrlKey && !e.shiftKey) { e.preventDefault(); location.href = to; }
      return;
    }
    if (a && !bar.contains(a) && (a.matches('[data-wq-edit]') || a.querySelector('[data-wq-edit], [data-q-field]'))) e.preventDefault();
  }, true);

  toggle.addEventListener('click', function () {
    if (document.activeElement && document.activeElement.isContentEditable) document.activeElement.blur();
    editing = !editing;
    toggle.setAttribute('aria-pressed', String(editing)); toggle.textContent = editing ? 'Editing on' : 'Editing off';
    status(editing ? 'Click any text to edit it. It saves when you click away.' : 'Editing off. Questions and releases open as editable drafts.');
    apply();
  });

  // home.js redraws the question list from questions/index.json after load; decorate whatever list is current.
  var section = document.querySelector('.tool-box.questions');
  if (section) new MutationObserver(function () { decorateQuestions(); }).observe(section, { childList: true, subtree: true });
  fetch('/api/pages').then(function (r) { return r.ok ? r.json() : []; }).catch(function () { return []; })
    .then(function (pages) { (pages || []).forEach(function (pg) { editViews[pg.route] = pg.id; }); });
  fetch('/api/homepage-questions').then(function (r) { return r.ok ? r.json() : []; }).catch(function () { return []; })
    .then(function (list) { registry = list || []; decorateQuestions(); });
  apply();
})();
