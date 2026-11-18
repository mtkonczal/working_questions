/* Mr. Capital Share: an original mid-century cartoon guide in the Economics Bureau palette (navy ink, white, amber).
   Top hat, curled moustache, grin, bow tie, pointer stick. Drawn for this project; not based on any trademarked mascot.
   pose: 'point' (pointer raised toward the chart) | 'present' (open palm). */
window.capitalSVG = function (pose, ink, amber) {
  ink = ink || '#153e5c'; amber = amber || '#e7aa28';
  const W = 'fill="#fff" stroke="' + ink + '" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"';
  const arm = pose === 'present'
    ? `<path d="M150 196q30-6 44-30" fill="none" stroke="${ink}" stroke-width="22" stroke-linecap="round"/>
       <path d="M188 168q4-16 18-18 10 0 8 8l-6 2q10-2 10 6t-10 6q6 4 0 10-8 6-24-2z" ${W}/>`
    : `<path d="M150 196q26-20 30-62" fill="none" stroke="${ink}" stroke-width="22" stroke-linecap="round"/>
       <path d="M184 34L178 138" stroke="${ink}" stroke-width="5" stroke-linecap="round"/><circle cx="184" cy="32" r="5" fill="${amber}" stroke="${ink}" stroke-width="3"/>
       <path d="M168 140q-4-16 10-20 8-2 12 4 6-2 8 4t-4 10q2 8-8 10-14 4-18-8z" ${W}/>`;
  return `<svg viewBox="0 0 230 250" role="img" aria-label="Mr. Capital Share, a cheerful cartoon guide in a top hat${pose === 'present' ? ', presenting' : ', pointing'}">
  <!-- jacket and shirt -->
  <path d="M40 250c0-50 26-74 72-74s74 24 74 74z" fill="${ink}"/>
  <path d="M92 178l20 46 20-46z" fill="#fff" stroke="${ink}" stroke-width="3"/>
  <path d="M100 186l12 8 12-8-4 14h-16z" fill="${amber}" stroke="${ink}" stroke-width="3" stroke-linejoin="round"/>
  <path d="M78 186l20 40M146 186l-20 40" stroke="#fff" stroke-width="3"/>
  <circle cx="72" cy="212" r="7" fill="#fff" stroke="${ink}" stroke-width="2.5"/>
  ${arm}
  <!-- neck, head, ears -->
  <path d="M100 160v20h24v-20" fill="#fff" stroke="${ink}" stroke-width="4"/>
  <ellipse cx="66" cy="118" rx="9" ry="13" ${W}/><ellipse cx="160" cy="118" rx="9" ry="13" ${W}/>
  <path d="M68 108c0-34 18-50 45-50s45 16 45 50c0 34-18 60-45 60s-45-26-45-60z" ${W}/>
  <!-- hair at the temples -->
  <path d="M70 98q4-14 14-18M156 98q-4-14-14-18" fill="none" stroke="${ink}" stroke-width="6" stroke-linecap="round"/>
  <!-- brows, eyes with highlights -->
  <path d="M86 92q9-8 18-2M122 90q9-6 18 2" fill="none" stroke="${ink}" stroke-width="5" stroke-linecap="round"/>
  <ellipse cx="96" cy="106" rx="5" ry="7" fill="${ink}"/><ellipse cx="130" cy="106" rx="5" ry="7" fill="${ink}"/>
  <circle cx="98" cy="103" r="1.8" fill="#fff"/><circle cx="132" cy="103" r="1.8" fill="#fff"/>
  <!-- nose, cheeks -->
  <path d="M113 110q10 10 0 16" fill="none" stroke="${ink}" stroke-width="4" stroke-linecap="round"/>
  <circle cx="84" cy="128" r="6" fill="${amber}" opacity=".55"/><circle cx="144" cy="128" r="6" fill="${amber}" opacity=".55"/>
  <!-- curled moustache and grin -->
  <path d="M113 132c-8-4-18-2-22 4-3 4-8 3-9-1 0 8 8 10 14 7 6-2 11-6 17-6s11 4 17 6c6 3 14 1 14-7-1 4-6 5-9 1-4-6-14-8-22-4z" fill="${ink}"/>
  <path d="M94 142q19 18 38 0" fill="#fff" stroke="${ink}" stroke-width="4" stroke-linejoin="round"/>
  <path d="M98 145h30" stroke="${ink}" stroke-width="2"/>
  <!-- top hat, amber band -->
  <path d="M80 16h66l-4 52H84z" fill="${ink}"/>
  <path d="M83 52h60l-1 12H84z" fill="${amber}"/>
  <path d="M60 70q53-12 106 0 4 6-4 8-49-8-98 0-8-2-4-8z" fill="${ink}"/>
</svg>`;
};
