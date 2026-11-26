/* Filter the baked question list by title, summary, and answer text (no fetch, works from file://). */
(function () {
  var input = document.getElementById("find"), list = document.getElementById("qlist"), none = document.getElementById("none"), count = document.getElementById("count");
  if (!input || !list) return;
  var items = Array.prototype.slice.call(list.children);
  function filter() {
    var words = input.value.trim().toLowerCase().split(/\s+/).filter(Boolean), shown = 0;
    items.forEach(function (li) {
      var hay = li.getAttribute("data-text") || "";
      var ok = words.every(function (w) { return hay.indexOf(w) >= 0; });
      li.hidden = !ok; if (ok) shown++;
    });
    if (count) count.textContent = shown ? shown + (shown === 1 ? " question" : " questions") : "No matching questions";
    if (none) none.hidden = shown > 0;
  }
  input.addEventListener("input", filter);
  filter();
})();
