const catalog = JSON.parse(document.querySelector('#catalog').textContent);
const dialog = document.querySelector('#archive');
const query = document.querySelector('#query');
const browse = document.querySelector('#browse');
const clear = document.querySelector('#clear');
const results = document.querySelector('.results');
const dateFormat = new Intl.DateTimeFormat('en-US', {month:'short', day:'numeric', year:'numeric', timeZone:'UTC'});
function render() {
  const words = query.value.toLowerCase().trim().split(/\s+/);
  const matches = catalog.filter(q => words.every(word => [q.title,q.slug,q.summary].join(' ').toLowerCase().includes(word)));
  document.querySelector('#count').textContent = matches.length ? matches.length + (matches.length === 1 ? ' question' : ' questions') : 'No matching questions';
  const list = document.querySelector('#matches');
  list.replaceChildren();
  for (const q of matches) {
    const item = document.createElement('li');
    const row = document.createElement(q.date ? 'a' : 'div');
    row.className = 'result';
    if (q.date) row.href = 'questions/' + q.slug + '/index.html';
    const title = document.createElement('strong');
    title.textContent = q.title;
    const meta = document.createElement('small');
    meta.textContent = q.date ? dateFormat.format(new Date(q.date)) : 'No published briefing';
    row.append(title,meta);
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
