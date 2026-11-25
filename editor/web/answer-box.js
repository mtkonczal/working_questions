// "Homepage answer": the one sentence shown when a reader hovers this question on the homepage. Question pages only.
// Stored in the question registry (content/questions/questions.yml), not in the story, so saving is separate from Publish.
(function () {
  const page = location.pathname.split("/").filter(Boolean)[1];
  const box = document.getElementById("answer-box"); if (!box || !page) return;
  const field = document.getElementById("answer-text"), save = document.getElementById("answer-save");
  const count = document.getElementById("answer-count"), status = document.getElementById("answer-status");
  const url = "/api/page/" + encodeURIComponent(page) + "/answer";
  let saved = "", max = 240;
  const norm = (t) => t.split(/\s+/).filter(Boolean).join(" ");
  function refresh() {
    const n = norm(field.value).length;
    count.textContent = n + " / " + max;
    count.className = n > max ? "over" : "";
    save.disabled = norm(field.value) === saved || n > max;
    if (!save.disabled) status.textContent = "Unsaved";
    else if (status.textContent === "Unsaved") status.textContent = "";
  }
  fetch(url).then((r) => r.json()).then((d) => {
    if (!d.applies) return;
    box.hidden = false; max = d.max || max; saved = d.answer; field.value = d.answer;
    if (!d.registered) { field.disabled = true; status.textContent = "Not in the question registry yet: run python3 -m editor questions add."; }
    refresh();
  }).catch(() => {});
  field.addEventListener("input", refresh);
  save.onclick = async () => {
    save.disabled = true; status.textContent = "Saving\u2026";
    try {
      const r = await fetch(url, { method: "PUT", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ previous: saved, answer: field.value }) });
      const d = await r.json();
      if (!r.ok) throw new Error(d.error || "Could not save the answer.");
      saved = d.answer; field.value = d.answer; status.textContent = d.answer ? "Saved. The homepage now shows it." : "Removed from the homepage."; refresh();
    } catch (e) { status.textContent = e.message; save.disabled = false; }
  };
  window.addEventListener("beforeunload", (e) => { if (norm(field.value) !== saved) { e.preventDefault(); e.returnValue = ""; } });
})();
