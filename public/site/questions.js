// Archive page filter: hides entries whose title and summary (baked into data-text) lack every typed word. No network.
(function () {
  var input = document.getElementById('find'), none = document.getElementById('none');
  var items = Array.prototype.slice.call(document.querySelectorAll('#qlist .q'));
  if (!input) return;
  input.addEventListener('input', function () {
    var words = input.value.toLowerCase().split(/\s+/).filter(Boolean), shown = 0;
    items.forEach(function (li) {
      var t = li.getAttribute('data-text') || '';
      var ok = words.every(function (w) { return t.indexOf(w) !== -1; });
      li.hidden = !ok; if (ok) shown++;
    });
    if (none) none.hidden = shown !== 0;
  });
})();
