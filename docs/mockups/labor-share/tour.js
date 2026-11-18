/* "Have Mr. Capital Share walk you through it": a modal tour over any dropdown study. It drives the page's own state through
   two callbacks, so the dropdowns, chart and tour never disagree.
   LSTour.open({ get: () => state, set: (id, value) => void, theme: { ink, amber } }) */
(function () {
  const M = window.LSM, ARGS = window.LS_ARGS, SHORT = window.LS_SHORT;
  const ORDER = ['scope', 'props', 'taxes', 'housing', 'govt', 'dep', 'ipp', 'income', 'from'];
  const LINES = {
    intro: 'Capital Share is the name, and the other half of the national pie is my business. Folks argue about how big labor’s half really is. Let’s walk through every choice, the case for and against, and you decide.',
    scope: 'First, whose income are we dividing? The whole economy, or just the corporations?',
    props: 'Now, the plumber who owns her van. Part of what she earns is her work and part is the van. How much is labor?',
    taxes: 'Sales taxes and property taxes come off the top before anyone is paid. Where do they go?',
    housing: 'Every homeowner, the accountants say, pays rent to himself. Do we count that as capital’s income?',
    govt: 'Uncle Sam pays wages but earns no profit. Keep him in the picture?',
    dep: 'Machines wear out. Is the wear and tear somebody’s income?',
    ipp: 'Software and research: a machine that lasts, or an everyday expense?',
    income: 'Do we size the economy by what it spends or by what it earns?',
    from: 'Last one: where does the story start?',
    end: 'There you have it: your labor share, built by you. Since {from} it {dir} {n} points. Since 1980, {all80} of the {total} ways to measure it fall.'
  };
  let cfg, step, root;
  const effText = d => d === null ? 'not available' : Math.abs(d) < 0.05 ? 'no change' : `${M.pts(d)} pts ${d < 0 ? 'steeper decline' : 'flatter decline'}`;
  function steps() { const s = cfg.get(); return ORDER.filter(id => M.isActive(s.choices, id)); }
  function opts(id) { return id === 'from' ? M.STARTS.map(y => ({ v: y, label: String(y) })) : M.LS.CHOICES.find(c => c.id === id).options; }
  function draw() {
    const s = cfg.get(), list = steps(), t = cfg.theme || {};
    const r = M.result(s.choices, s.from);
    let body;
    if (step < 0) body = `<p class="tq">${LINES.intro}</p><div class="tnav"><button data-act="close">No thanks</button><button class="go" data-act="next">Let’s go</button></div>`;
    else if (step >= list.length) {
      const all = M.allChanges(1980), down = all.filter(x => x.r.pp < 0).length;
      body = `<p class="tq">${LINES.end.replace('{from}', r.y0).replace('{dir}', r.pp < 0 ? 'fell' : 'rose').replace('{n}', M.pts(r.pp)).replace('{all80}', down === all.length ? 'all' : down).replace('{total}', all.length)}</p>
        <div class="tnav"><button data-act="back">Back</button><button class="go" data-act="close">Back to my chart</button></div>`;
    } else {
      const id = list[step], e = M.effects(s, id), cur = id === 'from' ? s.from : s.choices[id];
      body = `<p class="tstep">${step + 1} of ${list.length}: ${SHORT[id]}</p><p class="tq">${LINES[id]}</p><div class="topts">` +
        opts(id).map(o => { const a = ARGS[id][o.v], p = String(o.v) === String(cur);
          return `<button class="topt" data-v="${o.v}" aria-pressed="${p}" ${e[o.v] === null ? 'disabled' : ''}>
            <span class="tl"><b>${o.label}</b><span>${p ? 'your pick' : effText(e[o.v])}</span></span>
            <span class="tpro"><b>For:</b> ${a.pro}</span><span class="tcon"><b>Against:</b> ${a.con}</span></button>`; }).join('') +
        `</div><div class="tnav"><button data-act="back">Back</button><span class="tnow">Your measure now: ${M.pct(r.end)} in ${M.LAST}, ${M.signed(r.pp)} pts since ${r.y0}</span><button class="go" data-act="next">${step === list.length - 1 ? 'Finish' : 'Next'}</button></div>`;
    }
    root.querySelector('.tbody').innerHTML = body;
    root.querySelector('.tface').innerHTML = capitalSVG(step < 0 || step >= list.length ? 'present' : 'point', t.ink, t.amber);
    const f = root.querySelector('.tbody .go, .tbody .topt[aria-pressed=true]') || root.querySelector('.tbody button'); f && f.focus();
  }
  function close() { root.remove(); document.body.removeAttribute('data-modal-open'); cfg.onClose && cfg.onClose(); }
  window.LSTour = {
    open(c) {
      cfg = c; step = -1;
      root = document.createElement('div'); root.className = 'tour'; root.setAttribute('role', 'dialog'); root.setAttribute('aria-modal', 'true');
      root.setAttribute('aria-label', 'Mr. Capital Share walks you through the choices');
      root.innerHTML = `<div class="tcard"><button class="tx" data-act="close" aria-label="Close the tour">×</button><div class="tface"></div><div class="tbody" aria-live="polite"></div></div>`;
      document.body.appendChild(root); document.body.setAttribute('data-modal-open', '');
      root.addEventListener('click', e => {
        if (e.target === root) return close();
        const b = e.target.closest('button'); if (!b || b.disabled) return;
        const act = b.dataset.act;
        if (act === 'close') return close();
        if (act === 'next') step++; else if (act === 'back') step = Math.max(-1, step - 1);
        else if (b.classList.contains('topt')) { const id = steps()[step]; cfg.set(id, id === 'from' ? +b.dataset.v : b.dataset.v); }
        draw();
      });
      root.addEventListener('keydown', e => { if (e.key === 'Escape') close(); });
      draw();
    }
  };
})();
