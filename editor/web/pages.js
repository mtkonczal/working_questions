const $ = id => document.getElementById(id);
const feedback = $('feedback');
const choices = $('choices');
const save = document.querySelector('form button');
let entries;
let saving = false;

async function request(url, options) {
  const response = await fetch(url, options);
  const data = await response.json();
  if (!response.ok) throw Error(data.error || 'Could not load editor data.');
  return data;
}

async function directory() {
  const pages = await request('/api/pages');
  const events = (window.CALENDAR_DATA?.events || []).filter(event =>
    event.schedule_status === 'scheduled' && Date.parse(event.starts_at_utc) <= Date.now()
  ).sort((a,b) => Date.parse(b.starts_at_utc) - Date.parse(a.starts_at_utc));
  const published = await request('/releases/index.json').catch(() => ({}));
  const releases = pages.filter(page => page.kind !== 'question').map(page => {
    const event = events.find(event => event.analysis_url === page.route + '/index.html');
    const stamp = event?.starts_at_utc || published.collections?.[page.route.split('/')[1]]?.last_published_at;
    return {page, event, stamp};
  }).sort((a,b) => Number(Boolean(b.event)) - Number(Boolean(a.event)) ||
    (Date.parse(b.stamp) || 0) - (Date.parse(a.stamp) || 0));
  if (location.hash === '#latest' && releases[0]?.stamp) {
    location.replace('/p/' + releases[0].page.id);
    return;
  }
  function add(list, page, detail) {
    const row = document.createElement('li');
    const link = document.createElement('a');
    link.href = '/p/' + page.id;
    link.textContent = page.title;
    row.append(link);
    if (detail) {
      const meta = document.createElement('small');
      meta.textContent = detail;
      row.append(meta);
    }
    list.append(row);
  }
  const format = new Intl.DateTimeFormat('en-US', {dateStyle:'medium', timeZone:'America/New_York'});
  releases.forEach(({page,event,stamp}, i) => {
    const prefix = event ? (i === 0 ? 'Latest release · ' : 'Released ') : 'Briefing published ';
    add($('releases'), page, stamp && prefix + format.format(new Date(stamp)));
  });
  pages.filter(page => page.kind === 'question').forEach(page => add($('questions'), page));
}

function selection() {
  return Array.from(choices.querySelectorAll('input:checked'), input => input.value);
}
function drawChoices() {
  choices.replaceChildren();
  const ordered = entries.slice().sort((a,b) =>
    (a.status === 'current' ? a.order : Infinity) - (b.status === 'current' ? b.order : Infinity));
  for (const question of ordered) {
    const label = document.createElement('label');
    const input = document.createElement('input');
    input.type = 'checkbox';
    input.value = question.slug;
    input.checked = question.status === 'current';
    const grip = document.createElement('span');
    grip.className = 'grip';
    grip.textContent = '\u2807\u2807';       // two braille-dot columns: a grab handle
    grip.setAttribute('aria-hidden', 'true');
    const text = document.createElement('span');
    text.textContent = question.title;
    const move = document.createElement('span');
    move.className = 'move';
    for (const [dir, glyph, name] of [[-1, '\u2191', 'up'], [1, '\u2193', 'down']]) {
      const button = document.createElement('button');
      button.type = 'button';
      button.textContent = glyph;
      button.dataset.dir = dir;
      button.setAttribute('aria-label', 'Move ' + question.title + ' ' + name);
      move.append(button);
    }
    label.append(grip, input, text, move);
    choices.append(label);
  }
  save.disabled = true;
  updateMoves();
}
// Order on the homepage is the order of the checked rows here. Drag a row (or use its arrows) to reorder; arrows swap a checked row with its nearest checked neighbor.
function updateMoves() {
  const rows = Array.from(choices.querySelectorAll('label'));
  const on = rows.filter(row => row.querySelector('input').checked);
  for (const row of rows) {
    const checked = on.includes(row), i = on.indexOf(row);
    row.classList.toggle('off', !checked);
    row.draggable = checked;                 // only selected questions have a position, so only they can be dragged
    const [up, down] = row.querySelectorAll('.move button');
    up.disabled = !checked || i === 0;
    down.disabled = !checked || i === on.length - 1;
  }
}
choices.addEventListener('click', event => {
  const button = event.target.closest('.move button');
  if (!button || button.disabled) return;
  const row = button.closest('label');
  const on = Array.from(choices.querySelectorAll('label')).filter(r => r.querySelector('input').checked);
  const other = on[on.indexOf(row) + Number(button.dataset.dir)];
  if (!other) return;
  if (button.dataset.dir === '-1') other.before(row); else other.after(row);
  updateMoves();
  button.disabled ? row.querySelector('.move button:not(:disabled)')?.focus() : button.focus();
  save.disabled = false;
  feedback.textContent = 'Unsaved selection';
});
// Drag to reorder: drop a selected row above or below the row under the pointer (by which half of it the pointer is in).
let dragged = null;
function clearDrop() {
  for (const row of choices.querySelectorAll('.drop-before,.drop-after')) row.classList.remove('drop-before', 'drop-after');
}
choices.addEventListener('dragstart', event => {
  const row = event.target.closest && event.target.closest('label');
  if (!row || !row.draggable) return;
  dragged = row;
  event.dataTransfer.effectAllowed = 'move';
  event.dataTransfer.setData('text/plain', row.querySelector('input').value);
  requestAnimationFrame(() => row.classList.add('dragging'));
});
choices.addEventListener('dragover', event => {
  const row = dragged && event.target.closest('label');
  if (!row) return;
  event.preventDefault();
  clearDrop();
  if (row === dragged) return;
  const box = row.getBoundingClientRect();
  row.classList.add(event.clientY < box.top + box.height / 2 ? 'drop-before' : 'drop-after');
});
choices.addEventListener('drop', event => {
  const row = dragged && event.target.closest('label');
  if (!row) return;
  event.preventDefault();
  if (row !== dragged) {
    if (row.classList.contains('drop-before')) row.before(dragged); else row.after(dragged);
    updateMoves();
    save.disabled = false;
    feedback.textContent = 'Unsaved selection';
  }
  clearDrop();
});
choices.addEventListener('dragend', () => {
  if (dragged) dragged.classList.remove('dragging');
  dragged = null;
  clearDrop();
});
choices.onchange = () => {
  updateMoves();
  save.disabled = false;
  feedback.textContent = 'Unsaved selection';
};
document.querySelector('form').onsubmit = async event => {
  event.preventDefault();
  saving = true;
  choices.disabled = save.disabled = true;
  feedback.textContent = 'Saving…';
  try {
    entries = await request('/api/homepage-questions', {method:'PUT', headers:{'Content-Type':'application/json'},
      body:JSON.stringify({previous:entries, selected:selection()})});
    drawChoices();
    feedback.textContent = 'Homepage selection saved.';
  } catch (error) {
    feedback.textContent = error.message;
    save.disabled = false;
  } finally {
    saving = choices.disabled = false;
  }
};
async function navigate() {
  const picker = location.hash === '#homepage';
  $('directory').hidden = picker;
  $('homepage').hidden = !picker;
  for (const link of document.querySelectorAll('.page-nav a')) {
    if (link.hash === (picker ? '#homepage' : '#pages')) link.setAttribute('aria-current','page');
    else link.removeAttribute('aria-current');
  }
  feedback.textContent = picker && !save.disabled ? 'Unsaved selection' : '';
  if (picker && !entries) {
    try { entries = await request('/api/homepage-questions'); drawChoices(); }
    catch (error) { feedback.textContent = error.message; }
  }
}
window.addEventListener('beforeunload', event => {
  if (saving || !save.disabled) event.preventDefault();
});
window.addEventListener('hashchange', navigate);
navigate();
directory().catch(error => { feedback.textContent = error.message; });
