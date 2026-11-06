// Pause/resume control for the Lab's decorative motif. No network requests.
(function () {
  var lab = document.querySelector('.lab'), btn = lab && lab.querySelector('.motion-toggle');
  if (!btn) return;
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return; // nothing animates; keep control hidden
  btn.hidden = false;
  btn.addEventListener('click', function () {
    var paused = lab.classList.toggle('paused');
    btn.setAttribute('aria-pressed', String(paused));
    btn.textContent = paused ? 'Resume animation' : 'Pause animation';
  });
})();
