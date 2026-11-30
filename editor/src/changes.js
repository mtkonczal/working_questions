// Changes panel: the saved draft compared with an earlier version (a published edition or a git commit).
// The diff is git's own `--word-diff=porcelain`, computed by the editor service; this file only draws it.
// Off by default; one toolbar button toggles it and the choice is remembered in this browser.

const OPEN_KEY = "wq-changes-open", VIEW_KEY = "wq-changes-view";
const store = {
  get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } },
  set(k, v) { try { localStorage.setItem(k, v); } catch (e) {} },
};

export function initChanges({ page, editorRevision, isDirty, loadDisk }) {
  const $ = (s) => document.querySelector(s);
  const btn = $("#changes-btn"), panel = $("#changes"), grid = $(".ed-grid");
  const sel = $("#changes-source"), body = $("#changes-body"), meta = $("#changes-meta"), stale = $("#changes-stale");
  const viewBtns = [...panel.querySelectorAll("[data-view]")], chartsBtn = $("#charts-btn");
  const PICKER_KEY = "wq-changes-charts";
  let open = false, view = store.get(VIEW_KEY) === "old" ? "old" : "diff", last = null, timer = null, loaded = false;

  function setView(v) {
    view = v; store.set(VIEW_KEY, v);
    viewBtns.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.view === v)));
    if (last) render(last);
  }

  async function loadSources() {
    const r = await fetch("/api/page/" + page + "/history").then((x) => x.json()).catch(() => null);
    sel.replaceChildren();
    if (!r || !r.sources.length) { body.textContent = "No earlier version: this story has not been published or committed yet."; return false; }
    const groups = { published: "Published editions", commit: "Commits that changed this file" };
    for (const [kind, label] of Object.entries(groups)) {
      const items = r.sources.filter((s) => s.kind === kind); if (!items.length) continue;
      const g = document.createElement("optgroup"); g.label = label;
      items.forEach((s) => { const o = document.createElement("option"); o.value = s.id; o.textContent = s.label; g.append(o); });
      sel.append(g);
    }
    sel.value = r.default; loaded = true; return true;
  }

  async function refresh(force) {
    if (!open || !sel.value) return;
    const r = await fetch("/api/page/" + page + "/diff?source=" + encodeURIComponent(sel.value));
    const j = await r.json().catch(() => ({}));
    if (!r.ok) { body.textContent = "Could not load the comparison: " + (j.error || r.status); last = null; return; }
    const key = j.source.id + "@" + j.revision;
    if (!force && last && last.key === key) { showStale(j.revision); return; }
    last = { ...j, key }; render(last); showStale(j.revision);
  }

  // The panel reads the file on disk. If an agent saved over it, the editor still holds the older text until reloaded.
  function showStale(diskRev) {
    const behind = diskRev !== editorRevision();
    stale.hidden = !behind; if (!behind) return;
    stale.replaceChildren();
    const p = document.createElement("span");
    p.textContent = isDirty() ? "The file on disk changed and you have unsaved edits. Saving will ask which to keep." : "The file on disk changed since this editor loaded it. ";
    stale.append(p);
    if (!isDirty()) {
      const b = document.createElement("button"); b.type = "button"; b.textContent = "Load it into the editor";
      b.onclick = () => { if (last && !isDirty()) { loadDisk(last.text, last.meta, last.revision); showStale(last.revision); } }; stale.append(b);
    }
  }

  function render(d) {
    const c = d.counts;
    meta.textContent = c.hunks ? `${c.hunks} change${c.hunks === 1 ? "" : "s"} · ${c.added} word${c.added === 1 ? "" : "s"} added · ${c.removed} removed` : "No changes since this version.";
    body.replaceChildren(); body.className = "changes-body " + view;
    if (view === "old") { body.textContent = d.old_text; return; }
    const frag = document.createDocumentFragment();
    for (const s of d.segments) {
      if (s.type === "context") frag.append(s.text);
      else if (s.type === "add" || s.type === "del") { const e = document.createElement(s.type === "add" ? "ins" : "del"); e.textContent = s.text; frag.append(e); }
      else if (s.side === "common") frag.append("\n");
      else { const e = document.createElement(s.side === "add" ? "ins" : "del"); e.className = "nl"; e.textContent = "¶"; e.title = s.side === "add" ? "Line break added" : "Line break removed"; frag.append(e); if (s.side === "add") frag.append("\n"); }
    }
    body.append(frag);
  }

  function setCharts(v) {     // with Changes open, the chart list is a third column only on request
    store.set(PICKER_KEY, v ? "1" : "0"); chartsBtn.setAttribute("aria-pressed", String(v)); grid.classList.toggle("with-picker", v);
  }

  async function setOpen(v) {
    open = v; store.set(OPEN_KEY, v ? "1" : "0");
    btn.setAttribute("aria-pressed", String(v)); panel.hidden = !v; grid.classList.toggle("with-changes", v);
    clearInterval(timer);
    if (!v) return;
    if (!loaded && !(await loadSources())) return;
    refresh(true);
    timer = setInterval(() => { if (!document.hidden) refresh(false); }, 4000);   // agents save outside the editor; keep up with them
  }

  btn.hidden = false;
  btn.onclick = () => setOpen(!open);
  sel.onchange = () => refresh(true);
  viewBtns.forEach((b) => (b.onclick = () => setView(b.dataset.view)));
  setView(view);
  document.addEventListener("story-saved", () => refresh(false));
  document.addEventListener("story-committed", async () => { loaded = false; const cur = sel.value; if (open && await loadSources()) { if ([...sel.options].some((o) => o.value === cur)) sel.value = cur; refresh(true); } });
  chartsBtn.onclick = () => setCharts(chartsBtn.getAttribute("aria-pressed") !== "true");
  setCharts(store.get(PICKER_KEY) === "1");
  if (store.get(OPEN_KEY) === "1") setOpen(true);
}
