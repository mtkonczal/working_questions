/* Mr. Surplus, Esq.: an original 1940s economic-pamphlet capitalist (top hat, waxed handlebar, pince-nez, cigar, money bag).
   Drawn for this project in black ink on white. Not based on any trademarked mascot. mood: 'smug' | 'cross'. */
window.surplusSVG = function (mood) {
  const mouth = mood === 'cross'
    ? '<path d="M98 140q12-8 24 0" fill="none" stroke="#000" stroke-width="4" stroke-linecap="round"/>'
    : '<path d="M96 136q14 12 28 0" fill="none" stroke="#000" stroke-width="4" stroke-linecap="round"/>';
  const brows = mood === 'cross'
    ? '<path d="M84 92l20 6M136 92l-20 6" stroke="#000" stroke-width="5" stroke-linecap="round"/>'
    : '<path d="M84 94q10-8 20-2M116 92q10-6 20 2" fill="none" stroke="#000" stroke-width="5" stroke-linecap="round"/>';
  return `<svg viewBox="0 0 230 330" role="img" aria-label="Mr. Surplus, a cartoon capitalist in a top hat, looking ${mood === 'cross' ? 'cross' : 'pleased with himself'}">
  <g stroke-linejoin="round">
    <!-- trousers and spats -->
    <rect x="80" y="276" width="26" height="38" fill="#fff" stroke="#000" stroke-width="4"/><rect x="118" y="276" width="26" height="38" fill="#fff" stroke="#000" stroke-width="4"/>
    <path d="M87 278v34M94 278v34M100 278v34M125 278v34M132 278v34M138 278v34" stroke="#000" stroke-width="2.5"/>
    <path d="M72 326q0-14 20-14h16v14zM152 326q0-14-20-14h-16v14z" fill="#000"/>
    <!-- body: black tailcoat, white waistcoat, watch chain -->
    <ellipse cx="112" cy="222" rx="72" ry="66" fill="#000"/>
    <path d="M112 166c-28 0-40 30-40 58s16 52 40 52 40-24 40-52-12-58-40-58z" fill="#fff" stroke="#000" stroke-width="4"/>
    <path d="M80 228q32 22 64 0" fill="none" stroke="#000" stroke-width="3" stroke-dasharray="3 4"/>
    <circle cx="112" cy="196" r="3.5" fill="#000"/><circle cx="112" cy="214" r="3.5" fill="#000"/><circle cx="112" cy="252" r="3.5" fill="#000"/>
    <circle cx="144" cy="230" r="7" fill="#fff" stroke="#000" stroke-width="3"/>
    <!-- money bag in left hand -->
    <path d="M18 250c-4-26 10-40 24-44l-6-10h22l-6 10c14 4 26 18 22 44-2 14-56 14-56 0z" fill="#fff" stroke="#000" stroke-width="4"/>
    <path d="M36 196q11 8 22 0" fill="none" stroke="#000" stroke-width="4"/>
    <text x="47" y="245" text-anchor="middle" font-family="League Gothic,Arial Narrow,sans-serif" font-size="15" fill="#000">SURPLUS</text>
    <path d="M60 214q-6-14 16-22" fill="none" stroke="#000" stroke-width="14" stroke-linecap="round"/>
    <!-- right arm, thumb in lapel -->
    <path d="M168 196q22 26 2 46" fill="none" stroke="#000" stroke-width="16" stroke-linecap="round"/>
    <circle cx="160" cy="236" r="9" fill="#fff" stroke="#000" stroke-width="3.5"/>
    <!-- collar and bow tie -->
    <path d="M88 160l24 14 24-14" fill="#fff" stroke="#000" stroke-width="4"/>
    <path d="M100 168l12 8-12 8zM124 168l-12 8 12 8z" fill="#000"/>
    <!-- head with jowls -->
    <path d="M70 112c0-30 18-46 42-46s42 16 42 46c0 26-14 50-42 50s-42-24-42-50z" fill="#fff" stroke="#000" stroke-width="4"/>
    <path d="M78 140q34 30 68 0" fill="none" stroke="#000" stroke-width="3"/>
    ${brows}
    <circle cx="96" cy="108" r="3.6" fill="#000"/><circle cx="128" cy="108" r="3.6" fill="#000"/>
    <circle cx="96" cy="108" r="9" fill="none" stroke="#000" stroke-width="2.5"/><circle cx="128" cy="108" r="9" fill="none" stroke="#000" stroke-width="2.5"/>
    <path d="M105 108h14" stroke="#000" stroke-width="2.5"/><path d="M137 110q14 10 8 30" fill="none" stroke="#000" stroke-width="1.5"/>
    <circle cx="112" cy="121" r="9" fill="#fff" stroke="#000" stroke-width="4"/>
    <!-- waxed handlebar moustache -->
    <path d="M112 128c-10-2-18 2-24 6-6 4-12 2-14-4 2 10 12 12 20 8 8-3 14-6 18-6 4 0 10 3 18 6 8 4 18 2 20-8-2 6-8 8-14 4-6-4-14-8-24-6z" fill="#000"/>
    ${mouth}
    <!-- cigar and smoke -->
    <rect x="122" y="138" width="34" height="8" rx="2" fill="#fff" stroke="#000" stroke-width="3" transform="rotate(-14 122 142)"/>
    <path d="M160 128q8-8 2-16t4-16q6-6 2-14" fill="none" stroke="#000" stroke-width="2.5"/>
    <!-- top hat -->
    <path d="M78 22h68v52H78z" fill="#000"/>
    <path d="M78 60h68v8H78z" fill="#fff"/>
    <ellipse cx="112" cy="76" rx="56" ry="9" fill="#000"/>
  </g></svg>`;
};
