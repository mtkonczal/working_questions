/* Weighted inflation distribution. Everything is computed in the browser from the inlined
 * schema 2 artifact (no fetch, so the page works from disk), following slice_reference() in R/export.R:
 *  - base-period weights at month t-k+weight_offset (CPI offset 1, PCE 0), renormalized over included items
 *  - CPI: unadjusted for 12 months; adjusted where both endpoints exist, else unadjusted, for 1/3/6
 *  - both published endpoints must exist and be positive; a base weight > 0 is required
 *  - a slice is unavailable below 90% covered base-period weight
 *  - a base weight month with no published weights at all falls back to the latest earlier month with weights
 * No interpolation, no bridging.
 */
const InflationMath = (() => {
  const WEIGHT_FLOOR = 0.90;
  const EDGES = [-Infinity, ...Array.from({length: 31}, (_, i) => Math.round((-0.10 + 0.01 * i) * 1e10) / 1e10), Infinity];
  const NBINS = EDGES.length - 1;
  const ok = v => Number.isFinite(v) && v > 0;
  const rateOf = (num, den, k) => Math.pow(num / den, 12 / k) - 1;

  function pick(m, it, pos, bp, k) {
    const at = sid => sid == null ? null : [m.index[sid][pos], m.index[sid][bp]];
    const u = at(it.unadjusted), a = at(it.adjusted), good = v => v && ok(v[0]) && ok(v[1]);
    if (m.series_rule === 'single') return good(a) ? {v: a, type: 'adjusted'} : null;
    if (k === 12) return good(u) ? {v: u, type: 'unadjusted'} : null;
    if (good(a)) return {v: a, type: 'adjusted'};
    if (good(u)) return {v: u, type: 'unadjusted'};
    return null;
  }
  const leafItems = m => m._leaves || (m._leaves = m.items.filter(i => i.kind !== 'headline'));

  const hasWeights = (m, i) => { const t = m.weight_total[i]; return t != null && Number.isFinite(t); };
  // Items in the slice ending at grid position `pos`. Base weight month = t-k+offset. When that month has no
  // published weights at all, use the most recent EARLIER month that has them (never a later one); an item
  // missing inside a month that has weights is just excluded. baseTotal is NaN when no weights exist.
  function sliceItems(m, pos, k) {
    const n = m.months.length, bp = pos - k, wReq = pos - k + m.weight_offset;
    const out = {items: [], pos, bp, wp: wReq, wpRequested: wReq, baseTotal: NaN};
    if (pos < 0 || pos >= n || bp < 0 || wReq < 0 || wReq >= n) return out;
    let wp = wReq; while (wp >= 0 && !hasWeights(m, wp)) wp--;
    out.wp = wp; if (wp < 0) return out;
    out.baseTotal = m.weight_total[wp];
    let sum = 0;
    for (const it of leafItems(m)) {
      const w0 = m.weights[it.id][wp];
      if (!(Number.isFinite(w0) && w0 > 0)) continue;
      const sv = pick(m, it, pos, bp, k);
      if (!sv) continue;
      const rate = rateOf(sv.v[0], sv.v[1], k);
      if (!Number.isFinite(rate)) throw Error('Non-finite computed index ratio');
      out.items.push({id: it.id, name: it.name, rate, series: sv.type, baseWeight: w0}); sum += w0;
    }
    for (const x of out.items) x.weight = x.baseWeight / sum;
    out.sumBase = sum;
    return out;
  }
  function headline(m, pos, k) {
    const bp = pos - k; if (pos < 0 || bp < 0 || pos >= m.months.length) return NaN;
    const sid = (m.series_rule === 'single' || k < 12) ? m.headline.adjusted : m.headline.unadjusted;
    const a = m.index[sid][pos], b = m.index[sid][bp];
    return ok(a) && ok(b) ? rateOf(a, b, k) : NaN;
  }
  // Lower weighted median: first item (sorted by rate, stable) whose cumulative weight reaches 0.5.
  function weightedMedian(rates, w) {
    const o = rates.map((_, i) => i).sort((a, b) => rates[a] - rates[b] || a - b); let c = 0;
    for (const i of o) { c += w[i]; if (c >= 0.5 - 1e-12) return rates[i]; }
    return NaN;
  }
  // Symmetric weighted trimmed mean; boundary items are cut fractionally.
  function trimmedMean(rates, w, trim) {
    const o = rates.map((_, i) => i).sort((a, b) => rates[a] - rates[b] || a - b);
    let hi = 0, num = 0, den = 0;
    for (const i of o) {
      const lo = hi; hi += w[i];
      const keep = Math.max(0, Math.min(hi, 1 - trim) - Math.max(lo, trim));
      num += keep * rates[i]; den += keep;
    }
    return den > 0 ? num / den : NaN;
  }
  function binOf(x) { let b = 0; while (b + 1 < NBINS && EDGES[b + 1] <= x) b++; return b; }

  // opts: {threshold (decimal), trim (decimal per tail), mode: 'spend'|'count'}
  function sliceStats(m, pos, k, opts = {}) {
    const threshold = opts.threshold ?? 0.03, trim = opts.trim ?? 0.25, mode = opts.mode ?? 'spend';
    const s = sliceItems(m, pos, k), items = s.items, n = items.length;
    const covered = n && Number.isFinite(s.baseTotal) && s.baseTotal > 0 ? s.sumBase / s.baseTotal : 0;
    const w = items.map(x => mode === 'count' ? 1 / n : x.weight), rates = items.map(x => x.rate);
    const r = {pos, window: k, items, nItems: n, covered, available: covered >= WEIGHT_FLOOR, headline: headline(m, pos, k),
      baseTotal: s.baseTotal, wp: s.wp, wpRequested: s.wpRequested, bp: s.bp, mode, w,
      weightMonth: s.wp >= 0 && s.wp < m.months.length ? m.months[s.wp] : null,
      weightMonthRequested: s.wpRequested >= 0 && s.wpRequested < m.months.length ? m.months[s.wpRequested] : null};
    r.weightFallback = r.weightMonth != null && r.weightMonth !== r.weightMonthRequested;
    r.weightedMean = n ? rates.reduce((a, x, i) => a + w[i] * x, 0) : NaN;
    r.weightedMedian = n ? weightedMedian(rates, w) : NaN;
    r.trimmedMean = n ? trimmedMean(rates, w, trim) : NaN;
    r.nAbove = rates.filter(x => x > threshold).length;
    r.shareAbove = n ? items.reduce((a, x, i) => a + (x.rate > threshold ? x.weight : 0), 0) : NaN;       // spending share
    r.shareAboveSel = n ? items.reduce((a, x, i) => a + (x.rate > threshold ? w[i] : 0), 0) : NaN;         // share under the chosen weighting
    r.hist = {count: new Array(NBINS).fill(0), share: new Array(NBINS).fill(0)};
    items.forEach((x, i) => { const b = binOf(x.rate); x.bin = b; r.hist.count[b]++; r.hist.share[b] += w[i]; });
    return r;
  }
  // Plain-language reason a slice cannot be shown.
  function reason(m, st, k) {
    if (st.pos - k < 0) return `There is no price history ${k} months before ${m.months[st.pos]}.`;
    if (st.weightMonth == null) return `Missing weights: no expenditure weights were published at or before the base month (${st.weightMonthRequested ?? 'outside the history'}).`;
    if (st.nItems === 0) return 'Missing prices: no item has published prices at both ends of this window.';
    return `Missing prices: only ${(100 * st.covered).toFixed(1)} percent of the basket has published prices at both ends of the window (minimum 90 percent).`;
  }
  // Which weights a slice used, in words; empty when the requested month was used.
  function weightNote(st) {
    return st.weightFallback ? `No weights were published for ${st.weightMonthRequested}, so weights from the latest earlier month with weights, ${st.weightMonth}, are used.` : '';
  }

  // ---- density: copied from piece.js (R density.default compatibility), with weights added to the binning ----
  function quantile(a, p) { const h = (a.length - 1) * p, i = Math.floor(h); return a[i] + (h - i) * ((a[i + 1] ?? a[i]) - a[i]); }
  function bandwidth(a) {
    if (a.length < 2) throw Error('At least two items are required.');
    const mean = a.reduce((s, x) => s + x, 0) / a.length;
    const sd = Math.sqrt(a.reduce((s, x) => s + (x - mean) ** 2, 0) / (a.length - 1));
    let lo = Math.min(sd, (quantile(a, .75) - quantile(a, .25)) / 1.34);
    if (!lo) lo = sd || Math.abs(a[0]) || 1;
    return .9 * lo * a.length ** (-.2);
  }
  // Spending-weighted bandwidth: Silverman's rule 0.9 * min(sd_w, IQR_w / 1.34) * n_eff^(-1/5) with
  //   sd_w   = sqrt( sum w (x - mean_w)^2 / (1 - sum w^2) )   (unbiased for reliability weights),
  //   IQR_w  from weighted quartiles interpolated at cumulative-weight midpoints (clamped at the ends),
  //   n_eff  = 1 / sum w^2 (Kish effective sample size).
  // Equal weights reproduce the unweighted sd and n; quartiles differ slightly from R's type 7.
  function bandwidthWeighted(a, w) {
    const sw2 = w.reduce((s, x) => s + x * x, 0), neff = 1 / sw2;
    if (neff < 2) throw Error('At least two effective items are required.');
    const mean = a.reduce((s, x, i) => s + w[i] * x, 0), sd = Math.sqrt(a.reduce((s, x, i) => s + w[i] * (x - mean) ** 2, 0) / (1 - sw2));
    const cum = []; let c = 0; w.forEach(x => { cum.push(c + x / 2); c += x; });
    const q = p => { if (p <= cum[0]) return a[0]; if (p >= cum[cum.length - 1]) return a[a.length - 1];
      let i = 0; while (cum[i + 1] < p) i++; return a[i] + (p - cum[i]) / (cum[i + 1] - cum[i]) * (a[i + 1] - a[i]); };
    let lo = Math.min(sd, (q(.75) - q(.25)) / 1.34); if (!lo) lo = sd || Math.abs(a[0]) || 1;
    return .9 * lo * neff ** (-.2);
  }
  function gauss(z, bw) { return Math.exp(-.5 * (z / bw) ** 2) / (Math.sqrt(2 * Math.PI) * bw); }
  // values and weights (weights sum to 1). weightedBw: use the weighted rule above (spending weights); otherwise bw.nrd0 of the values.
  function density(values, weights, from, to, weightedBw = false) {
    const idx = values.map((_, i) => i).sort((x, y) => values[x] - values[y]);
    const a = idx.map(i => values[i]), wt = idx.map(i => weights[i]);
    const bw = weightedBw ? bandwidthWeighted(a, wt) : bandwidth(a), n = 512, lo = from - 4 * bw, up = to + 4 * bw, step = (up - lo) / (n - 1);
    const bins = new Float64Array(2 * n), k = new Float64Array(2 * n);
    a.forEach((x, j) => { const pos = (x - lo) / step, i = Math.floor(pos), f = pos - i;
      if (i >= 0 && i < n) bins[i] += (1 - f) * wt[j];
      if (i + 1 >= 0 && i + 1 < n) bins[i + 1] += f * wt[j]; });
    for (let i = 0; i < 2 * n; i++) k[i] = gauss((i <= n ? i : i - 2 * n) * step, bw);
    const y = new Float64Array(n);
    for (let i = 0; i < n; i++) { let s = 0; for (let j = 0; j < n; j++) if (bins[j]) s += bins[j] * k[(j - i + 2 * n) % (2 * n)]; y[i] = Math.max(0, s); }
    const xs = [], ys = [];
    for (let i = 0; i < n; i++) { const x = from + (to - from) * i / (n - 1), pos = (x - lo) / step, j = Math.floor(pos), f = pos - j;
      xs.push(x); ys.push(y[j] + f * (y[j + 1] - y[j])); }
    return {x: xs, y: ys, bw};
  }
  return {WEIGHT_FLOOR, EDGES, NBINS, sliceItems, sliceStats, headline, weightedMedian, trimmedMean, reason, weightNote, density, bandwidth, bandwidthWeighted};
})();
if (typeof module !== 'undefined' && module.exports) module.exports = InflationMath;

if (typeof document !== 'undefined') (() => {
let DATA, META;
try {
 DATA=JSON.parse(document.getElementById('distribution-data').textContent);
 META=JSON.parse(document.getElementById('metadata-data').textContent);
 if(DATA.schema!==2 || META.schema!==2) throw Error('Unsupported data schema');
} catch(error) {
 const message=document.getElementById('unavailable');message.hidden=false;message.textContent='The data could not be read. Reload the page to try again.';
 document.getElementById('chart').style.display='none';document.querySelectorAll('button,select,input').forEach(el=>el.disabled=true);return;
}
const $ = id => document.getElementById(id);
let state={form:'density',mode:'spend',threshold:3,side:'above'}, current, comparison, exportLines=[];
const pct=x=>(100*x).toFixed(1)+'%';
const monthLabel=m=>new Date(m+'-01T12:00:00Z').toLocaleDateString('en-US',{month:'short',year:'numeric',timeZone:'UTC'});
function populate(){const m=DATA.measures[$('measure').value], old=$('month').value, cmp=$('comparison').value; const months=m.months.filter((v,i)=>i>=12).slice().reverse();$('month').replaceChildren(...months.map(v=>new Option(monthLabel(v),v)));$('comparison').replaceChildren(new Option('No comparison',''),...months.map(v=>new Option(monthLabel(v),v)));if(months.includes(old))$('month').value=old;else $('month').value=months.find(v=>InflationMath.sliceStats(m,m.months.indexOf(v),+$('window').value).available)||months[0];if(months.includes(cmp))$('comparison').value=cmp;}
function year(){const [y,m]=$('month').value.split('-'),v=(+y-1)+'-'+m; if([...$('comparison').options].some(o=>o.value===v)){$('comparison').value=v;draw();}else $('status').textContent='No comparison month exists one year earlier.';}
function quantile(items,p){return d3.quantileSorted(items.map(i=>i.rate).sort((a,b)=>a-b),p);}
function palette(){const s=getComputedStyle(document.body);return Object.fromEntries(['ink','muted','accent','second','rule','surface'].map(k=>[k,s.getPropertyValue('--'+k).trim()]));}
function draw(){
 const measure=$('measure').value,m=DATA.measures[measure],k=+$('window').value;
 current=InflationMath.sliceStats(m,m.months.indexOf($('month').value),k,{mode:state.mode,threshold:state.threshold/100});
 comparison=$('comparison').value?InflationMath.sliceStats(m,m.months.indexOf($('comparison').value),k,{mode:state.mode,threshold:state.threshold/100}):null;
 const c=palette(),small=innerWidth<760,W=small?620:1100,H=small?410:345,margin={left:55,right:18,top:25,bottom:60};
 const svg=d3.select('#chart').attr('viewBox',`0 0 ${W} ${H}`);svg.selectAll('*').remove();
 const annual=k<12?'Annualized price change (%)':'12-month price change (%)';
 $('subtitle').textContent=state.form==='density'?`${state.mode==='spend'?'Basket-weighted':'Equal-item'} density (per pp) · ${annual}`:`${state.mode==='spend'?'Covered basket':'Items'} per 1 pp bin (%) · ${annual}`;
 $('caption').textContent=`${measure==='CPI'?'BLS, CPI-U, '+(k===12?'unadjusted':'mixed seasonal adjustment'):'BEA, PCE'}. No price interpolation. Mike Konczal.`;
 $('legend').replaceChildren();
 for(const [date,cls] of [[$('month').value,''],...(comparison?.available?[[$('comparison').value,'compare']]:[])]){const key=document.createElement('span');key.className='key '+cls;const sw=document.createElement('span');sw.className='swatch';key.append(sw,document.createTextNode(measure+' · '+monthLabel(date)));$('legend').append(key);}
 $('unavailable').hidden=current.available;$('chart').style.display=current.available?'block':'none';$('unavailable').textContent=current.available?'':InflationMath.reason(m,current,k);$('download').disabled=!current.available;
 $('coverage').textContent=`${current.nItems} eligible items cover ${pct(current.covered)} of the basket. ${InflationMath.weightNote(current)} Every date uses its own eligible basket.`;
 $('comparison-note').textContent=comparison&&!comparison.available?'Comparison unavailable: '+InflationMath.reason(m,comparison,k):comparison?`${monthLabel($('comparison').value)}: ${comparison.nItems} items, ${pct(comparison.covered)} coverage. ${InflationMath.weightNote(comparison)}`:'Add an earlier month to compare the shape and spread.';
 $('vintage').textContent=Object.entries(META.sources).map(([key,v])=>`${key}: ${v.run_id}, retrieved ${v.retrieved_utc}.`).join(' ');
 if(!current.available){$('cropnote').textContent='Choose another month or window. No missing prices are filled.';renderResults();return;}
 const sets=[current,...(comparison?.available?[comparison]:[])],tail=+$('tails').value/100;
 let lo=d3.min(sets,s=>quantile(s.items,tail)),hi=d3.max(sets,s=>quantile(s.items,1-tail));
 const pad=Math.max((hi-lo)*.06,.002);lo-=pad;hi+=pad;
 const x=d3.scaleLinear().domain([lo*100,hi*100]).range([margin.left,W-margin.right]);
 let paths=[],bins=[];
 if(state.form==='density')paths=sets.map(s=>InflationMath.density(s.items.map(i=>i.rate),s.w,lo,hi,state.mode==='spend'));
 else bins=sets.map(s=>{const map=new Map();s.items.forEach((it,i)=>{const b=Math.floor(it.rate*100);map.set(b,(map.get(b)||0)+s.w[i]*100);});return [...map].map(([a,v])=>({a,b:a+1,v})).filter(b=>b.b>lo*100&&b.a<hi*100);});
 const max=state.form==='density'?d3.max(paths,p=>d3.max(p.y)/100):d3.max(bins,b=>d3.max(b,d=>d.v));
 const y=d3.scaleLinear().domain([0,max*1.1||1]).nice().range([H-margin.bottom,margin.top]);
 svg.append('defs').append('clipPath').attr('id','plotclip').append('rect').attr('x',margin.left).attr('y',margin.top).attr('width',W-margin.left-margin.right).attr('height',H-margin.top-margin.bottom);
 for(const tick of y.ticks(4)){svg.append('line').attr('x1',margin.left).attr('x2',W-margin.right).attr('y1',y(tick)).attr('y2',y(tick)).attr('stroke',c.rule);svg.append('text').attr('x',margin.left-10).attr('y',y(tick)+5).attr('text-anchor','end').text(d3.format('.2~f')(tick));}
 const plot=svg.append('g').attr('clip-path','url(#plotclip)');
 if(paths.length)paths.forEach((p,i)=>{const line=d3.line().x((v,j)=>x(p.x[j]*100)).y(v=>y(v/100));plot.append('path').attr('d',line(p.y)).attr('fill','none').attr('stroke',i?c.second:c.accent).attr('stroke-width',i?3:4).attr('stroke-dasharray',i?'9 6':null);});
 else bins.forEach((bs,i)=>bs.forEach(b=>plot.append('rect').attr('x',x(b.a)+1).attr('width',Math.max(1,x(b.b)-x(b.a)-2)).attr('y',y(b.v)).attr('height',y(0)-y(b.v)).attr('fill',i?'none':c.accent).attr('stroke',i?c.second:c.accent).attr('stroke-width',i?2:0).attr('stroke-dasharray',i?'5 3':null)));
 const t=x(state.threshold);if(t>=margin.left&&t<=W-margin.right){plot.append('line').attr('x1',t).attr('x2',t).attr('y1',margin.top).attr('y2',H-margin.bottom).attr('stroke',c.ink).attr('stroke-dasharray','3 5');svg.append('text').attr('x',Math.min(t+8,W-110)).attr('y',18).text(state.threshold+'% threshold');}
 for(const tick of x.ticks(small?5:9)){svg.append('text').attr('x',x(tick)).attr('y',H-margin.bottom+25).attr('text-anchor','middle').text(d3.format('.2~f')(tick)+'%');}
 svg.append('text').attr('x',(W+margin.left)/2).attr('y',H-10).attr('text-anchor','middle').text(annual);
 svg.selectAll('text').attr('font-family','Arial, sans-serif').attr('font-size',small?20:15).attr('fill',c.ink);
 const hidden=sets.map((s,i)=>{const outside=s.items.filter(it=>it.rate<lo||it.rate>hi);return `${monthLabel(i?$('comparison').value:$('month').value)}: ${outside.length} items, ${pct(outside.reduce((a,it)=>a+it.weight,0))} of covered weight outside view`;});
 $('cropnote').textContent=`${tail?`View uses the central ${100-2*tail*100}% of items for each date, with shared axes and a small margin.`:'Full item range shown.'} ${hidden.join('; ')}. Statistics use all eligible items.`;
 exportLines=[$('cropnote').textContent,$('coverage').textContent,$('comparison-note').textContent];
 renderResults();
}
function result(s){if(!s?.available)return null;const its=s.items.filter(i=>state.side==='above'?i.rate>state.threshold/100:i.rate<state.threshold/100);return {n:its.length,item:its.length/s.nItems,weight:its.reduce((a,i)=>a+i.weight,0)};}
function renderResults(){const r=result(current),rc=result(comparison);$('results').replaceChildren();if(!r){$('results').textContent='Shares unavailable for this selection.';return;}const desc=document.createElement('p');desc.className='result-date';desc.textContent=`${monthLabel($('month').value)} · strictly ${state.side} ${state.threshold}%`;const nums=document.createElement('div');nums.className='numbers';for(const [val,label]of [[pct(r.item),`${r.n} of ${current.nItems} items`],[pct(r.weight),'of covered basket weight']]){const d=document.createElement('div');d.className='number';const strong=document.createElement('strong');strong.textContent=val;const span=document.createElement('span');span.textContent=label;d.append(strong,span);nums.append(d);}$('results').append(desc,nums);if(rc){const p=document.createElement('p');p.className='compare-result';p.textContent=`${monthLabel($('comparison').value)}: ${pct(rc.item)} of items · ${pct(rc.weight)} of covered basket weight`; $('results').append(p);}}
function calculate(){const raw=$('threshold').value,v=Number(raw);if(raw.trim()===''||!Number.isFinite(v)){$('threshold-error').textContent='Enter a finite inflation rate.';$('threshold').setAttribute('aria-invalid','true');$('threshold').focus();return;}$('threshold-error').textContent='';$('threshold').removeAttribute('aria-invalid');state.threshold=v;state.side=$('side').value;draw();}
$('threshold').onkeydown=e=>{if(e.key==='Enter')calculate();};
for(const id of ['window','month','comparison','tails'])$(id).onchange=draw;
$('measure').onchange=()=>{populate();draw();};
function choose(b){const key=b.dataset.form?'form':'mode';state[key]=b.dataset[key];document.querySelectorAll(`[data-${key}]`).forEach(el=>el.setAttribute('aria-pressed',el===b));draw();};
async function downloadPNG(){const b=$('download');b.disabled=true;b.setAttribute('aria-busy','true');try{const width=1500,canvas=document.createElement('canvas');canvas.width=width;canvas.height=1000;const ctx=canvas.getContext('2d'),c=palette();ctx.fillStyle=c.surface;ctx.fillRect(0,0,width,1000);ctx.fillStyle=c.ink;ctx.font='32px Arial';ctx.fillText('Inflation across price categories',55,55);ctx.font='21px Arial';ctx.fillText($('subtitle').textContent,55,95);let lx=55;for(const [i,key] of [...$('legend').children].entries()){ctx.strokeStyle=i?c.second:c.accent;ctx.lineWidth=3;ctx.setLineDash(i?[9,6]:[]);ctx.beginPath();ctx.moveTo(lx,125);ctx.lineTo(lx+35,125);ctx.stroke();ctx.setLineDash([]);ctx.fillText(key.textContent,lx+47,132);lx+=310;}const clone=$('chart').cloneNode(true);clone.setAttribute('xmlns',$('chart').namespaceURI);const blob=new Blob([new XMLSerializer().serializeToString(clone)],{type:'image/svg+xml'}),url=URL.createObjectURL(blob);try{const img=new Image();img.src=url;await img.decode();ctx.drawImage(img,40,155,1420,510);}finally{URL.revokeObjectURL(url);}ctx.font='18px Arial';let yy=710;for(const text of [$('caption').textContent,...exportLines,$('results').innerText.replace(/\n/g,' · ')]){let line='';for(const word of text.split(' ')){if(ctx.measureText(line+word).width>1380){ctx.fillText(line,55,yy);yy+=25;line='';}line+=word+' ';}ctx.fillText(line,55,yy);yy+=30;}const png=await new Promise(resolve=>canvas.toBlob(resolve,'image/png'));if(!png)throw Error('PNG encoding failed');const u=URL.createObjectURL(png),a=document.createElement('a');a.href=u;a.download=`inflation-${$('measure').value}-${$('month').value}-${$('window').value}m.png`;a.click();setTimeout(()=>URL.revokeObjectURL(u),1000);$('status').textContent='PNG downloaded with dates, source, coverage and tail disclosure.';}catch(e){$('status').textContent='Download failed. Please try again. '+e.message;}finally{b.disabled=!current.available;b.removeAttribute('aria-busy');}};
populate();year();draw();
let resizeTimer;window.addEventListener('resize',()=>{clearTimeout(resizeTimer);resizeTimer=setTimeout(draw,100);});

$('download').addEventListener('click',downloadPNG);$('year').addEventListener('click',year);$('calculate').addEventListener('click',calculate);document.querySelectorAll('[data-form],[data-mode]').forEach(b=>b.addEventListener('click',()=>choose(b)));

})();
