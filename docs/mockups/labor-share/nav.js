/* Study switcher: a slim bar at the top of every study with previous / next and the index. Left and right arrow keys move between
   studies unless focus is in a form control. Include last in <body>: <script src="nav.js"></script>. */
(function () {
  const STUDIES = [
    ['01-switchboard', 'Switchboard'], ['02-plate', 'The Plate'], ['03-interview', 'Mr. Surplus Asks'], ['04-forking-paths', 'Forking Paths'],
    ['05-bureau', 'Bureau Control Panel'], ['06-pie', 'Who Gets the Pie'], ['07-card', 'One Card']
  ];
  window.LS_STUDIES = STUDIES;
  if (window.self !== window.top) return;   // no bar inside gallery thumbnails
  const here = location.pathname.split('/').pop().replace(/\.html$/, '') || 'index';
  const i = STUDIES.findIndex(s => s[0] === here);
  const n = STUDIES.length, prev = i < 0 ? n - 1 : (i - 1 + n) % n, next = i < 0 ? 0 : (i + 1) % n;
  const bar = document.createElement('nav');
  bar.setAttribute('aria-label', 'Design studies');
  bar.innerHTML = `<a href="${STUDIES[prev][0]}.html" rel="prev">← ${STUDIES[prev][1]}</a>
    <span>${i < 0 ? 'All studies' : `<a href="index.html">Study ${i + 1} of ${n}</a>: ${STUDIES[i][1]}`}</span>
    <a href="${STUDIES[next][0]}.html" rel="next">${STUDIES[next][1]} →</a>`;
  const css = document.createElement('style');
  css.textContent = `.ls-nav{position:sticky;top:0;z-index:50;display:flex;justify-content:space-between;align-items:center;gap:12px;
    padding:8px 16px;background:#1d1d1d;color:#fff;font:500 14px/1.3 Arial,sans-serif}
    .ls-nav a{color:#fff;text-decoration:none}.ls-nav a:hover{text-decoration:underline}
    .ls-nav span{text-align:center}.ls-nav a:focus-visible{outline:2px solid #e7aa28;outline-offset:2px}
    @media(max-width:520px){.ls-nav{font-size:12.5px;padding:7px 10px}}`;
  bar.className = 'ls-nav';
  document.head.appendChild(css);
  document.body.prepend(bar);
  addEventListener('keydown', e => {
    if (e.altKey || e.ctrlKey || e.metaKey || /^(INPUT|SELECT|TEXTAREA)$/.test(document.activeElement.tagName)) return;
    if (document.querySelector('[data-modal-open]')) return;
    if (e.key === 'ArrowLeft') location.href = STUDIES[prev][0] + '.html';
    if (e.key === 'ArrowRight') location.href = STUDIES[next][0] + '.html';
  });
})();
