/* Filter the baked question list by topic tab and title/summary/answer text (no fetch, works from file://). */
(function () {
  var input = document.getElementById("find"), list = document.getElementById("qlist"), none = document.getElementById("none"), count = document.getElementById("count");
  var tabsWrap = document.getElementById("qtabs");
  if (!input || !list) return;
  var items = Array.prototype.slice.call(list.children);
  var tabs = tabsWrap ? Array.prototype.slice.call(tabsWrap.querySelectorAll(".q-tab[data-cat]")) : [];
  var activeCat = "all";

  if (tabs.length && window.URLSearchParams) {
    var topicParam = new URLSearchParams(window.location.search).get("topic");
    if (topicParam && tabs.some(function (t) { return t.getAttribute("data-cat") === topicParam; })) {
      activeCat = topicParam;
      tabs.forEach(function (t) {
        t.setAttribute("aria-selected", String(t.getAttribute("data-cat") === activeCat));
      });
    }
  }

  function filter() {
    var words = input.value.trim().toLowerCase().split(/\s+/).filter(Boolean), shown = 0;
    items.forEach(function (li) {
      var cat = li.getAttribute("data-category") || "";
      var hay = li.getAttribute("data-text") || "";
      var catOk = activeCat === "all" || cat === activeCat;
      var textOk = words.every(function (w) { return hay.indexOf(w) >= 0; });
      var ok = catOk && textOk;
      li.hidden = !ok; if (ok) shown++;
    });
    if (count) count.textContent = shown ? shown + (shown === 1 ? " question" : " questions") : "No matching questions";
    if (none) none.hidden = shown > 0;
  }

  tabs.forEach(function (btn) {
    btn.addEventListener("click", function () {
      activeCat = btn.getAttribute("data-cat") || "all";
      tabs.forEach(function (t) { t.setAttribute("aria-selected", String(t === btn)); });
      filter();
    });
  });

  input.addEventListener("input", filter);
  filter();
})();
