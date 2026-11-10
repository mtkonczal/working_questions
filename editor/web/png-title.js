// Both the story editor and the local graphics preview edit the same chart override.
window.editPngTitle = async function (page, id, chartName) {
  const url = "/api/page/" + encodeURIComponent(page) + "/png-titles";
  const dialog = document.createElement("dialog");
  dialog.className = "title-dialog";
  dialog.setAttribute("aria-label", "Edit PNG title override");
  dialog.innerHTML = '<form><strong></strong><label>PNG title override<input type="text"></label>' +
    '<p>Leave blank to use the section subhead. A saved title carries into future editions.</p>' +
    '<p role="status"></p><button type="button">Cancel</button> <button type="submit">Save title</button></form>';
  dialog.querySelector("strong").textContent = chartName;
  const field = dialog.querySelector("input");
  const submit = dialog.querySelector('[type="submit"]');
  const cancel = dialog.querySelector('[type="button"]');
  const status = dialog.querySelector('[role="status"]');
  let previous;
  field.disabled = submit.disabled = true;
  cancel.onclick = () => dialog.close();
  dialog.addEventListener("close", () => dialog.remove(), {once: true});
  document.body.append(dialog);
  dialog.showModal();
  try {
    const response = await fetch(url);
    if (!response.ok) throw new Error("Could not load the saved title.");
    previous = (await response.json())[id] || "";
    field.value = previous;
    field.disabled = submit.disabled = false;
    field.focus(); field.select();
  } catch (error) { status.textContent = error.message; }
  dialog.querySelector("form").onsubmit = async event => {
    event.preventDefault();
    if (submit.disabled) return;
    submit.disabled = true;
    try {
      const response = await fetch(url + "/" + encodeURIComponent(id), {method: "PUT",
        headers: {"Content-Type": "application/json"}, body: JSON.stringify({previous, title: field.value})});
      const result = await response.json();
      if (!response.ok) throw new Error(result.error || "Could not save the title.");
      document.dispatchEvent(new CustomEvent("png-title-saved", {detail: {id, title: result[id] || ""}}));
      dialog.close();
    } catch (error) { status.textContent = error.message; submit.disabled = false; }
  };
};
