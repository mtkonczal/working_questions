const box = document.getElementById('about-text'), state = document.getElementById('save-state'), btn = document.getElementById('save-btn');
let previous = '';
const say = (cls, msg) => { state.className = cls; state.textContent = msg; };
fetch('/api/about').then(r => r.json()).then(d => { previous = box.value = d.text; say('saved', 'Loaded'); });
box.addEventListener('input', () => say('unsaved', 'Unsaved changes'));
async function save() {
  btn.disabled = true; say('saving', 'Saving...');
  try {
    const r = await fetch('/api/about', {method: 'PUT', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({previous, text: box.value})});
    const d = await r.json();
    if (!r.ok) throw new Error(d.error || 'Save failed');
    previous = d.text; say('saved', 'Saved and published ' + new Date().toLocaleTimeString());
  } catch (e) { say('failed', e.message); }
  btn.disabled = false;
}
btn.onclick = save;
document.addEventListener('keydown', e => { if ((e.metaKey || e.ctrlKey) && e.key === 's') { e.preventDefault(); save(); } });
