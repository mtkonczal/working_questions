// In-page editing for a question or release draft, loaded only by the editor's /edit/<page-id> view (a draft render, never a published page).
// Prose elements carry data-src="<first>-<last>", their line range in story.md. Clicking one opens its Markdown in place; saving splices those
// lines back into story.md (PUT /api/page/<id>/lines) and re-renders the draft, keeping the scroll position. A question's title and answer
// (data-fm) edit as plain text and save to its front matter (PUT /api/page/<id>/meta). Charts are not edited here: use the full editor.
(function () {
  'use strict';
  var info = JSON.parse(document.getElementById('wq-page').textContent);
  var api = '/api/page/' + info.page, source = null, revision = info.revision, open = null;
  var SCROLL_KEY = 'wq-edit-scroll:' + info.page;
  function norm(s) { return String(s || '').replace(/\s+/g, ' ').trim(); }
  document.documentElement.classList.add('wq-page-editing');

  // ---- toolbar
  var bar = document.createElement('div');
  bar.className = 'wq-bar'; bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Draft editing');
  bar.innerHTML = '<span class="wq-bar-title"></span><a href="/home-edit">Homepage</a><a href="/p/' + info.page + '">Full editor and Publish</a>' +
    '<span class="wq-status" role="status" aria-live="polite">Click any passage to edit its Markdown. Changes save to the draft, not the live site.</span>';
  bar.querySelector('.wq-bar-title').textContent = 'Draft: ' + info.title;
  document.body.appendChild(bar);
  var statusEl = bar.querySelector('.wq-status');
  function status(msg, isError) { statusEl.textContent = msg; statusEl.classList.toggle('wq-error', !!isError); }
  var brand = document.querySelector('header.site a.brand');      // the draft's own home link points into the work folder
  if (brand) brand.href = '/home-edit';

  function rerender() {
    sessionStorage.setItem(SCROLL_KEY, String(window.scrollY));
    location.href = '/edit/' + info.page;
  }
  function put(path, body) {
    return fetch(api + path, { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      .then(function (r) { return r.json().then(function (j) { if (!r.ok) throw new Error(j.error || ('Save failed (' + r.status + ')')); return j; }); });
  }

  // ---- the story source this render was made from
  fetch(api + '/source').then(function (r) { return r.json(); }).then(function (j) {
    source = j.text.split('\n');
    if (j.revision !== revision) status('The story changed on disk after this view rendered. Reload before editing.', true);
  }).catch(function () { status('Could not load the story source. Reload the page.', true); });

  // ---- prose blocks: Markdown in a text box
  function range(el) { var m = /^(\d+)-(\d+)$/.exec(el.dataset.src || ''); return m ? [+m[1], +m[2]] : null; }
  function close() {
    if (!open) return;
    open.box.remove(); open.el.hidden = false; open = null;
  }
  function edit(el) {
    var r = range(el);
    if (!r || !source) return;
    if (open && open.el === el) return;
    close();
    var previous = source.slice(r[0] - 1, r[1]).join('\n');
    var box = document.createElement('div'); box.className = 'wq-md';
    var ta = document.createElement('textarea');
    ta.value = previous.replace(/\s+$/, ''); ta.spellcheck = true; ta.setAttribute('aria-label', 'Markdown for this passage');
    var actions = document.createElement('div'); actions.className = 'wq-md-actions';
    actions.innerHTML = '<button type="button" class="wq-save">Save</button><button type="button" class="wq-cancel">Cancel</button>' +
      '<span>Markdown. Cmd+Enter saves, Escape cancels. Saving empty text deletes the passage.</span>';
    box.appendChild(ta); box.appendChild(actions);
    el.parentNode.insertBefore(box, el); el.hidden = true;
    open = { el: el, box: box };
    function fit() { ta.style.height = 'auto'; ta.style.height = (ta.scrollHeight + 2) + 'px'; }
    ta.addEventListener('input', fit); fit(); ta.focus();
    function save() {
      if (ta.value.replace(/\s+$/, '') === previous.replace(/\s+$/, '')) { close(); return; }
      status('Saving…');
      actions.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
      put('/lines', { base_revision: revision, start: r[0], end: r[1], previous: previous, text: ta.value })
        .then(function () { status('Saved. Re-rendering…'); rerender(); })
        .catch(function (e) {
          actions.querySelectorAll('button').forEach(function (b) { b.disabled = false; });
          status('Not saved: ' + e.message, true);
        });
    }
    actions.querySelector('.wq-save').addEventListener('click', save);
    actions.querySelector('.wq-cancel').addEventListener('click', function () { close(); status('Cancelled.'); });
    ta.addEventListener('keydown', function (e) {
      if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); save(); }
      if (e.key === 'Escape') { e.preventDefault(); close(); status('Cancelled.'); }
    });
  }
  document.addEventListener('click', function (e) {
    if (bar.contains(e.target) || (open && open.box.contains(e.target))) return;
    var el = e.target.closest && e.target.closest('[data-src]');
    if (!el) return;
    e.preventDefault();                      // a link inside a passage opens the passage instead of navigating
    edit(el);
  }, true);

  // ---- question title and answer: plain text, saved on leaving the field
  Array.prototype.forEach.call(document.querySelectorAll('[data-fm]'), function (el) {
    el.dataset.prev = norm(el.textContent);
    el.setAttribute('contenteditable', 'plaintext-only');
    if (el.contentEditable !== 'plaintext-only') el.setAttribute('contenteditable', 'true');
    el.addEventListener('focus', function () { el.dataset.focusText = el.textContent; });
    el.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') { e.preventDefault(); el.blur(); }
      if (e.key === 'Escape') { e.preventDefault(); el.textContent = el.dataset.prev; el.classList.remove('wq-failed'); el.blur(); }
    });
    el.addEventListener('blur', function () {
      var text = norm(el.textContent);
      if (text === el.dataset.prev) { el.textContent = el.dataset.prev; return; }
      status('Saving the ' + el.dataset.fm + '…'); el.classList.add('wq-saving');
      put('/meta', { base_revision: revision, field: el.dataset.fm, previous: el.dataset.prev, text: text })
        .then(function () { status('Saved. Re-rendering…'); rerender(); })
        .catch(function (e) { el.classList.remove('wq-saving'); el.classList.add('wq-failed'); status('Not saved: ' + e.message + ' Escape restores the saved text.', true); });
    });
  });

  // ---- after a re-render, return to where you were (charts mount after load, so restore once they have had a moment)
  var y = sessionStorage.getItem(SCROLL_KEY);
  if (y !== null) {
    sessionStorage.removeItem(SCROLL_KEY);
    var restore = function () { window.scrollTo(0, +y); };
    restore(); window.addEventListener('load', function () { restore(); setTimeout(restore, 300); });
  }
})();
