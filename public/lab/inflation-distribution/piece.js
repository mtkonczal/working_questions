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
  function coveredFraction(slice) {
    return slice.items.length && Number.isFinite(slice.baseTotal) && slice.baseTotal > 0
      ? slice.sumBase / slice.baseTotal : 0;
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
    const covered = coveredFraction(s);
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
  return {WEIGHT_FLOOR, EDGES, NBINS, coveredFraction, sliceItems, sliceStats, headline, weightedMedian, trimmedMean, reason, weightNote, density, bandwidth, bandwidthWeighted};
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
let committedTail=3;
function draw(){
 $('chart-tip').hidden=true;
 for(const event of ['pointermove','pointerdown','focus','keydown'])$('chart')['on'+event]=null;
 const measure=$('measure').value,m=DATA.measures[measure],k=+$('window').value;
 current=InflationMath.sliceStats(m,m.months.indexOf($('month').value),k,{mode:state.mode,threshold:state.threshold/100});
 comparison=$('comparison').value?InflationMath.sliceStats(m,m.months.indexOf($('comparison').value),k,{mode:state.mode,threshold:state.threshold/100}):null;
 const c=palette(),small=$('chart').parentElement.clientWidth<550,W=small?620:1100,H=small?410:345,margin={left:55,right:18,top:25,bottom:60};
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
 const sets=[current,...(comparison?.available?[comparison]:[])],tail=committedTail/100;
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
 enableInspection(svg,x,paths,bins,[$('month').value,...(comparison?.available?[$('comparison').value]:[])]);
 const hidden=sets.map((s,i)=>{const outside=s.items.filter(it=>it.rate<lo||it.rate>hi);return `${monthLabel(i?$('comparison').value:$('month').value)}: ${outside.length} items, ${pct(outside.reduce((a,it)=>a+it.weight,0))} of covered weight outside view`;});
 $('cropnote').textContent=`${tail?`View uses the central ${+(100-2*committedTail).toFixed(8)}% of items for each date, with shared axes and a small margin.`:'Full item range shown.'} ${hidden.join('; ')}. Statistics use all eligible items.`;
 exportLines=[$('cropnote').textContent,$('coverage').textContent,$('comparison-note').textContent];
 renderResults();
}
function crossesThreshold(item, selection){return selection.side==='above'?item.rate>selection.threshold/100:item.rate<selection.threshold/100;}
function result(s){if(!s?.available)return null;const its=s.items.filter(item=>crossesThreshold(item,state));return {n:its.length,item:its.length/s.nItems,weight:its.reduce((a,i)=>a+i.weight,0)};}
function resultRows(){
 return [[$('month').value,current],[$('comparison').value,comparison]]
   .filter(([date,s])=>date && s?.available)
   .map(([date,s])=>({date:monthLabel(date),total:s.nItems,...result(s)}));
}
function renderResults(){
 drawHistory($('measure').value,DATA.measures[$('measure').value]);
 const measure=$('measure').value;
 const dates=[$('month').value,...(comparison?.available?[$('comparison').value]:[])].map(monthLabel);
 $('chart-title').textContent=measure+' price changes, '+dates.join(' and ');
 $('result-title').textContent=measure+' categories '+state.side+' '+state.threshold+'%';
 const root=$('results');
 root.replaceChildren();
 if(!current.available){root.textContent='Shares unavailable for this selection.';return;}
 const table=document.createElement('table');
 table.innerHTML='<thead><tr><th>Ending month</th><th>Categories</th><th>Covered basket weight</th></tr></thead>';
 const body=table.createTBody();
 for(const r of resultRows()){
  const row=body.insertRow();
  row.innerHTML='<th scope="row">'+r.date+'</th><td>'+pct(r.item)+'<small>'+r.n+' of '+r.total+'</small></td><td>'+pct(r.weight)+'</td>';
 }
 root.append(table);
}
function bindCutoff(prefix, selection, redraw){
 const input=$(prefix+'threshold'), error=$(prefix+'threshold-error');
 function apply(){
  const value=input.valueAsNumber;
  if(!Number.isFinite(value)){
   error.textContent='Enter a finite inflation rate.';
   input.setAttribute('aria-invalid','true');
   input.focus();
   return;
  }
  error.textContent='';
  input.removeAttribute('aria-invalid');
  selection.threshold=value;
  selection.side=$(prefix+'side').value;
  redraw();
 }
 $(prefix+'calculate').addEventListener('click',apply);
 input.addEventListener('keydown',e=>{if(e.key==='Enter')apply();});
}

for(const id of ['window','month','comparison'])$(id).onchange=draw;
$('measure').onchange=()=>{populate();draw();};
function choose(b){const key=b.dataset.form?'form':'mode';state[key]=b.dataset[key];document.querySelectorAll(`[data-${key}]`).forEach(el=>el.setAttribute('aria-pressed',el===b));draw();};
async function downloadPNG(){
 const btn=$('download');btn.disabled=true;
 try{
  await document.fonts.ready;
  const cv=document.createElement('canvas'),W=1400;
  cv.width=W;cv.height=1600;
  const ctx=cv.getContext('2d'),c=palette();
  let y=50;
  function write(str,font,x=55){ctx.font=font;ctx.fillText(str,x,y);}
  ctx.fillStyle=c.surface;ctx.fillRect(0,0,W,cv.height);ctx.fillStyle=c.ink;
  write('Working Questions','bold 26px "Bodoni Moda"');y+=65;
  write($('chart-title').textContent,'bold 42px "Bodoni Moda"');y+=40;
  write($('subtitle').textContent,'24px Jost');y+=40;
  resultRows().forEach((r,i)=>{let x=55+i*230;ctx.strokeStyle=i?c.second:c.accent;ctx.setLineDash(i?[8,5]:[]);ctx.lineWidth=4;ctx.beginPath();ctx.moveTo(x,y-7);ctx.lineTo(x+42,y-7);ctx.stroke();write(r.date,'24px Jost',x+55);});
  y+=18;
  const svg=$('chart').cloneNode(true);svg.querySelector('.inspection-line')?.remove();svg.setAttribute('xmlns',$('chart').namespaceURI);
  const img=new Image();img.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(new XMLSerializer().serializeToString(svg));await img.decode();
  ctx.drawImage(img,45,y,W-90,375);y+=415;
  if(!document.documentElement.classList.contains('embedded')){
   write($('result-title').textContent,'600 32px Jost');y+=44;
   for(const [x,label] of [[55,'Ending month'],[360,'Categories'],[750,'Covered basket weight']])write(label,'22px Jost',x);
   for(const r of resultRows()){y+=48;write(r.date,'28px Jost');write(pct(r.item)+'   ('+r.n+' of '+r.total+')','32px Jost',360);write(pct(r.weight),'32px Jost',750);}
   y+=50;
  }
  for(const id of ['caption','cropnote','coverage','comparison-note']){
   ctx.font='19px Jost';let line='';
   for(const word of $(id).textContent.split(' ')){if(ctx.measureText(line+word).width>W-110){write(line,'19px Jost');y+=25;line='';}line+=word+' ';}
   write(line,'19px Jost');y+=30;
  }
  const out=document.createElement('canvas');out.width=W;out.height=y;out.getContext('2d').drawImage(cv,0,0);
  const a=document.createElement('a');a.download='inflation-'+$('measure').value+'-'+$('month').value+'.png';a.href=out.toDataURL();a.click();$('status').textContent='PNG downloaded.';
 }catch(e){$('status').textContent='Download failed. Please try again.';}finally{btn.disabled=!current.available;}
}
function setupTailInput(){
 const input=$('tails'),error=$('tail-error');
 function apply(){
  const n=input.valueAsNumber;
  const valid=Number.isFinite(n)&&n>=0&&n<50;
  input.setAttribute('aria-invalid',String(!valid));
  error.textContent=valid?'':'Enter a percentage from 0 to less than 50.';
  if(!valid)return;
  committedTail=n;
  document.querySelectorAll('[data-tail]').forEach(b=>b.setAttribute('aria-pressed',Number(b.dataset.tail)===n));
  draw();
 }
 input.onchange=apply;
 input.onkeydown=e=>{if(e.key==='Enter')apply();};
 document.querySelectorAll('[data-tail]').forEach(b=>b.onclick=()=>{input.value=b.dataset.tail;apply();});
}
function enableInspection(svg,x,paths,bins,dates){
 const chart=svg.node(),tip=$('chart-tip'),shell=chart.parentElement;
 const [low,high]=x.domain();
 const [left,right]=x.range();
 let rate;
 function show(value){
  rate=Math.max(low,Math.min(high,value));
  const bin=Math.floor(rate),density=paths.length>0;
  const heading=density?'Price change '+d3.format('.2~f')(rate)+'%':bin+'% to <'+(bin+1)+'% price change';
  const rows=dates.map((date,i)=>{
   let label;
   if(density){
    const series=paths[i],j=Math.min(series.x.length-1,Math.max(1,d3.bisectLeft(series.x,rate/100)));
    const t=Math.max(0,Math.min(1,(rate/100-series.x[j-1])/(series.x[j]-series.x[j-1])));
    const val=(series.y[j-1]*(1-t)+series.y[j]*t)/100;
    label=val.toFixed(3)+' density per pp';
   }else{
    const val=bins[i].find(b=>b.a===bin)?.v||0;
    label=val.toFixed(1)+'% of '+(state.mode==='spend'?'covered weight':'items');
   }
   return monthLabel(date)+' · '+label;
  });
  tip.textContent=[heading,...rows].join('\n');tip.hidden=false;
  const pointer=x(rate);
  svg.selectAll('.inspection-line').data([rate]).join('line').attr('class','inspection-line')
   .attr('x1',pointer).attr('x2',pointer).attr('y1',25).attr('y2',chart.viewBox.baseVal.height-60)
   .attr('stroke','currentColor').attr('stroke-opacity',0.5);
  const px=pointer/chart.viewBox.baseVal.width*chart.clientWidth;
  tip.style.left=Math.max(0,Math.min(shell.clientWidth-tip.offsetWidth,px+tip.offsetWidth+12>shell.clientWidth?px-tip.offsetWidth-8:px+8))+'px';
 }
 function hide(){tip.hidden=true;svg.selectAll('.inspection-line').remove();}
 function pointer(e){
  const [px,py]=d3.pointer(e,chart);
  if(px<left||px>right||py<20||py>chart.viewBox.baseVal.height-60){hide();return;}
  show(x.invert(px));
 }
 chart.onpointermove=pointer;chart.onpointerdown=pointer;
 chart.onpointerleave=e=>{if(e.pointerType==='mouse')hide();};
 chart.onfocus=()=>show(Math.max(low,Math.min(high,state.threshold)));
 chart.onblur=hide;
 chart.onkeydown=e=>{
  if(e.key==='Escape'){hide();return;}
  if(!['ArrowLeft','ArrowRight'].includes(e.key))return;
  e.preventDefault();show((rate??state.threshold)+(e.key==='ArrowRight'?1:-1)*(paths.length?(high-low)/100:1));
 };
}

const historyWindows = [
 {months:1, color:'#795987', dash:'3 3'},
 {months:3, color:'#a64a27', dash:'8 4'},
 {months:6, color:'#28796e', dash:'12 3 2 3'},
 {months:12, color:'#215c8a', dash:null}
];
const historySelection={side:'above',threshold:3};
let historyKey, historyRows;

const shownWindows=new Set(historyWindows.map(w=>w.months));
function visibleHistory(){
 const count=Number($('history-range').value);
 return count?historyRows.slice(-count):historyRows;
}
function periodLabel(rows){
 return monthLabel(rows[0].month)+' – '+monthLabel(rows.at(-1).month);
}
function plotHistory(svg,rows,width,height){
 const x = d3.scaleUtc().domain(d3.extent(rows,r=>r.date)).range([44,width-32]);
 const y = d3.scaleLinear().domain([0,1]).range([height-30,12]);
 svg.selectAll('*').remove();
 svg.attr('color','#12365a').attr('viewBox',`0 0 ${width} ${height}`);
 svg.append('g').attr('transform','translate(44,0)').call(
  d3.axisLeft(y).tickValues([0,.25,.5,.75,1]).tickFormat(d3.format('.0%')).tickSize(-(width-76))
 ).call(g=>g.select('.domain').remove()).call(g=>g.selectAll('line').attr('stroke','#c3d3e3'));
 svg.append('g').attr('transform',`translate(0,${height-30})`).call(
  d3.axisBottom(x).ticks(rows.length>24?d3.utcYear.every(Math.max(1,Math.ceil(rows.length/12/(width<550?4:9)))):(width<550?4:9)).tickSize(0).tickPadding(8).tickFormat(d3.utcFormat(rows.length<=24?'%b %y': '%Y'))
 );
 historyWindows.forEach(({color,dash,months},j)=>{
  if(!shownWindows.has(months))return;
  const line=d3.line().defined(r=>r.shares[j]!==null).x(r=>x(r.date)).y(r=>y(r.shares[j]));
  svg.append('path').attr('class','history-series').attr('d',line(rows))
   .attr('stroke',color).attr('stroke-dasharray',dash).attr('stroke-width',months===12?2.6:1.7).attr('fill','none');
 });
 return x;
}
function drawHistory(measure, m) {
 const key = [measure,historySelection.side,historySelection.threshold].join('/');
 if (key !== historyKey) {
  // The first 12 stored months supply base indexes before the selectable history.
  historyRows = m.months.slice(12).map((month, i) => ({
   month, date:new Date(month+'-01T00:00:00Z'),
   shares:historyWindows.map(({months}) => {
    const slice = InflationMath.sliceItems(m,i+12,months);
    if (InflationMath.coveredFraction(slice) < InflationMath.WEIGHT_FLOOR) return null;
    return slice.items.filter(item=>crossesThreshold(item,historySelection)).length / slice.items.length;
   })
  }));
  historyKey = key;
 }
 $('history-title').textContent = 'Share of '+measure+' categories '+historySelection.side+' '+historySelection.threshold+'% over time';
 const svg = d3.select('#history-chart');
 const width=Math.max(240,svg.node().parentElement.clientWidth);
 const height=width<550?230:290;
 const rows=visibleHistory();
 const x=plotHistory(svg,rows,width,height);
 $('history-period').textContent=periodLabel(rows);
 const cursor=svg.append('line').attr('y1',12).attr('y2',height-30).attr('stroke','var(--muted)').attr('stroke-dasharray','2 4');
 const defaultIndex=Math.max(0,rows.findIndex(r=>r.month===$('month').value));
 let index;
 function inspect(i){
  index=Math.max(0,Math.min(rows.length-1,i));
  const row=rows[index];
  cursor.attr('x1',x(row.date)).attr('x2',x(row.date));
  $('history-date').textContent=monthLabel(row.month);
  historyWindows.forEach(({months},j)=>{
   $('share-'+months).parentElement.hidden=!shownWindows.has(months);
   $('share-'+months).textContent=row.shares[j]===null?'Unavailable':pct(row.shares[j]);
  });
 }
 function point(e){
  inspect(d3.bisector(r=>r.date).center(rows,x.invert(d3.pointer(e,svg.node())[0])));
 }
 svg.on('pointermove pointerdown',point).on('pointerleave',e=>{if(e.pointerType==='mouse')inspect(defaultIndex);})
  .on('keydown',e=>{
   if(!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return;
   e.preventDefault();
   if(e.key==='Home')inspect(0);
   else if(e.key==='End')inspect(rows.length-1);
   else inspect(index+(e.key==='ArrowRight'?1:-1));
  });
 inspect(defaultIndex);
}

function refreshHistory(){
 const measure=$('measure').value;
 drawHistory(measure,DATA.measures[measure]);
}
for(const {months} of historyWindows){
 const button=document.createElement('button');
 button.type='button';
 button.textContent=months+(months===1?' month':' months');
 button.dataset.months=months;
 button.setAttribute('aria-pressed','true');
 button.onclick=()=>{
  if(shownWindows.has(months))shownWindows.delete(months);
  else shownWindows.add(months);
  for(const option of $('history-windows').children){
   const active=shownWindows.has(Number(option.dataset.months));
   option.setAttribute('aria-pressed',String(active));
   option.disabled=active&&shownWindows.size===1;
  }
  refreshHistory();
 };
 $('history-windows').append(button);
}
$('history-range').onchange=refreshHistory;
$('history-download').onclick=async()=>{
 const button=$('history-download');
 button.disabled=true;
 try{
  const rows=visibleHistory(),measure=$('measure').value;
  const title=$('history-title').textContent,period=periodLabel(rows);
  const filename=['inflation-breadth',measure,historySelection.side,historySelection.threshold,
   [...shownWindows].sort((a,b)=>a-b).join('-')+'m',rows[0].month,rows.at(-1).month].join('_')+'.png';
  const svg=d3.create('svg');
  plotHistory(svg,rows,1050,300);
  svg.selectAll('g').attr('font-family','sans-serif').attr('font-size',13);
  svg.attr('xmlns',svg.node().namespaceURI).attr('width',1050).attr('height',300);
  const windows=historyWindows.filter(w=>shownWindows.has(w.months));
  const image=new Image();
  image.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(new XMLSerializer().serializeToString(svg.node()));
  await Promise.all([image.decode(),document.fonts.ready]);
  const canvas=document.createElement('canvas');
  canvas.width=2200;canvas.height=1120;
  const ctx=canvas.getContext('2d');
  ctx.scale(2,2);ctx.fillStyle='white';ctx.fillRect(0,0,1100,560);
  ctx.fillStyle='#12365a';ctx.font='700 32px "Bodoni Moda", Georgia';ctx.fillText(title,32,52,1036);
  ctx.font='20px Jost, sans-serif';ctx.fillText(period,32,86);
  windows.forEach(({months,color,dash},i)=>{
   const x=32+i*155;
   ctx.beginPath();ctx.strokeStyle=color;ctx.lineWidth=3;ctx.setLineDash(dash?dash.split(' ').map(Number):[]);
   ctx.moveTo(x,120);ctx.lineTo(x+30,120);ctx.stroke();
   ctx.fillText(months+(months===1?' month':' months'),x+40,126);
  });
  ctx.drawImage(image,22,155);
  ctx.font='17px Jost, sans-serif';
  ctx.fillText('Each eligible category counts equally. Short windows are annualized. Gaps indicate less than 90% basket coverage.',32,492);
  ctx.fillText((measure==='CPI'?'BLS, CPI-U':'BEA, PCE')+' · Working Questions · Mike Konczal',32,525);
  const link=document.createElement('a');link.href=canvas.toDataURL();link.download=filename;link.click();
  $('history-status').textContent='History chart downloaded.';
 }catch(error){$('history-status').textContent='Download failed. Please try again.';}
 finally{button.disabled=false;}
};
bindCutoff('',state,draw);
bindCutoff('history-',historySelection,refreshHistory);
setupTailInput();populate();year();draw();
let resizeTimer;window.addEventListener('resize',()=>{clearTimeout(resizeTimer);resizeTimer=setTimeout(draw,100);});

$('download').addEventListener('click',downloadPNG);$('year').addEventListener('click',year);document.querySelectorAll('[data-form],[data-mode]').forEach(b=>b.addEventListener('click',()=>choose(b)));

})();
