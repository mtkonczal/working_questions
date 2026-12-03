const titleInput = document.getElementById('about-title');
const box = document.getElementById('about-text');
const state = document.getElementById('save-state');
const btn = document.getElementById('save-btn');
let previous = '', dirty = false;

const say = (cls, msg) => { state.className = cls; state.textContent = msg; };
const markDirty = () => { dirty = true; say('unsaved', 'Unsaved changes'); };

fetch('/api/about').then(r => r.json()).then(d => {
  previous = d.raw ?? d.text ?? '';
  titleInput.value = d.title ?? 'About this page';
  box.value = d.text ?? '';
  dirty = false;
  say('saved', 'Loaded');
});

titleInput.addEventListener('input', markDirty);
box.addEventListener('input', markDirty);

// ---- formatting: bold, italic, underline, link (matches story editor toolbar and Cmd/Ctrl-B, I, U, K)
const MARKS = { bold: '**', italic: '*', underline: '++' };

function replaceRange(from, to, text, selStart, selEnd) {
  box.focus();
  box.setSelectionRange(from, to);
  if (!document.execCommand || !document.execCommand('insertText', false, text)) {
    box.setRangeText(text, from, to, 'end');
  }
  box.setSelectionRange(selStart, selEnd);
  markDirty();
}

function toggleMark(kind) {
  const m = MARKS[kind], n = m.length;
  const from = box.selectionStart, to = box.selectionEnd, doc = box.value;
  const before = doc.slice(Math.max(0, from - n), from);
  const after = doc.slice(to, Math.min(doc.length, to + n));
  if (before === m && after === m) {
    replaceRange(from - n, to + n, doc.slice(from, to), from - n, to - n);
  } else if (from === to) {
    replaceRange(from, to, m + m, from + n, from + n);
  } else {
    replaceRange(from, to, m + doc.slice(from, to) + m, from + n, to + n);
  }
}

function linkAt() {
  const from = box.selectionStart, to = box.selectionEnd, doc = box.value;
  const lineStart = doc.lastIndexOf('\n', Math.max(0, from - 1)) + 1;
  const nl = doc.indexOf('\n', from);
  const lineEnd = nl < 0 ? doc.length : nl;
  const line = doc.slice(lineStart, lineEnd);
  const re = /\[([^\]]*)\]\(([^)\s]*)\)/g;
  let m;
  while ((m = re.exec(line))) {
    const start = lineStart + m.index, end = start + m[0].length;
    if (from >= start && to <= end) return { from: start, to: end, text: m[1], url: m[2] };
  }
  return null;
}

function askLink() {
  const dlg = document.getElementById('link-dialog');
  const url = document.getElementById('link-url');
  const rm = document.getElementById('link-remove');
  const st = document.getElementById('link-status');
  const from = box.selectionStart, to = box.selectionEnd;
  const existing = linkAt();
  const picked = box.value.slice(from, to);
  url.value = existing ? existing.url : (/^https?:\/\/\S+$/.test(picked) ? picked : '');
  rm.hidden = !existing;
  st.textContent = '';
  document.getElementById('link-ok').textContent = existing ? 'Update link' : 'Add link';
  dlg.returnValue = 'cancel';
  dlg.onclose = null;
  rm.onclick = () => { dlg.returnValue = 'remove'; dlg.close('remove'); };
  dlg.onclose = () => {
    if (dlg.returnValue === 'remove' && existing) {
      replaceRange(existing.from, existing.to, existing.text, existing.from + existing.text.length, existing.from + existing.text.length);
    } else if (dlg.returnValue === 'ok') {
      let u = url.value.trim();
      if (!u) { box.focus(); return; }
      if (!/^[a-z][a-z0-9+.-]*:/i.test(u) && !u.startsWith('/') && !u.startsWith('#')) u = 'https://' + u;
      if (existing) {
        const ins = '[' + existing.text + '](' + u + ')';
        replaceRange(existing.from, existing.to, ins, existing.from + ins.length, existing.from + ins.length);
      } else {
        const text = /^https?:\/\//.test(picked) || !picked ? (picked && from !== to ? picked : 'link text') : picked;
        const ins = '[' + text + '](' + u + ')';
        const selStart = picked && !/^https?:\/\//.test(picked) ? from + ins.length : from + 1;
        const selEnd = picked && !/^https?:\/\//.test(picked) ? from + ins.length : from + 1 + text.length;
        replaceRange(from, to, ins, selStart, selEnd);
      }
    } else {
      box.focus();
    }
  };
  dlg.showModal();
  url.focus();
  url.select();
}

function format(kind) {
  if (kind === 'link') askLink();
  else toggleMark(kind);
}

document.querySelectorAll('#fmt-bar [data-fmt]').forEach(b => {
  b.onmousedown = e => e.preventDefault();
  b.onclick = () => format(b.dataset.fmt);
});

box.addEventListener('keydown', e => {
  if (!(e.metaKey || e.ctrlKey) || e.altKey) return;
  const k = e.key.toLowerCase();
  if (k === 'b') { e.preventDefault(); format('bold'); }
  else if (k === 'i') { e.preventDefault(); format('italic'); }
  else if (k === 'u') { e.preventDefault(); format('underline'); }
  else if (k === 'k') { e.preventDefault(); format('link'); }
});

async function save() {
  btn.disabled = true;
  say('saving', 'Saving...');
  try {
    const r = await fetch('/api/about', {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ previous, title: titleInput.value, text: box.value }),
    });
    const d = await r.json();
    if (!r.ok) throw new Error(d.error || 'Save failed');
    previous = d.raw ?? d.text ?? '';
    titleInput.value = d.title ?? titleInput.value;
    box.value = d.text ?? box.value;
    dirty = false;
    say('saved', 'Saved and published ' + new Date().toLocaleTimeString());
  } catch (e) {
    say('failed', e.message);
  }
  btn.disabled = false;
}

btn.onclick = save;
document.addEventListener('keydown', e => {
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 's') { e.preventDefault(); save(); }
});
window.addEventListener('beforeunload', e => { if (dirty) { e.preventDefault(); e.returnValue = ''; } });
