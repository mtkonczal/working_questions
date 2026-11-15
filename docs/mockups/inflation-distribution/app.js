const $ = id => document.getElementById(id);
const selectedStudy = location.pathname.endsWith('selected.html');
const hybridStudy = selectedStudy || location.pathname.endsWith('hybrids.html');
const designs = selectedStudy ? [['desk-standard','Chart Desk','Selected direction · Standard site typography, with connected letterforms disabled']] : hybridStudy ? [
 ['desk-bodoni','Bodoni headline','Chart Desk + Signal · Oversized Bodoni headline, Caslon introduction, Jost controls'],
 ['desk-split','Split headline','Chart Desk + Signal · A two-line Bodoni title balanced by the introduction'],
 ['desk-jost','Jost headline','Chart Desk + Signal · Oversized Jost title with Bodoni chart and section headings']
] : [
 ['paper','Blue paper','Site family · A white chart sheet, familiar Bodoni typography, open controls'],
 ['desk','Chart desk','Site family · A wide chart with a navy control strip for repeated exploration'],
 ['reading','Reading room','Site family · A centered introduction and a quieter, narrower reading layout'],
 ['signal','Signal','Exploration · Oversized sans typography, teal curves, a mint control surface'],
 ['plum','Plum','Exploration · Violet chart accents and a dark, high-contrast results section'],
 ['gallery','Gallery','Exploration · Forest green, Caslon headings, and a generous white chart canvas']
];
let state={form:'density',mode:'spend',threshold:3,side:'above'}, current, comparison, exportLines=[];
const pct=x=>(100*x).toFixed(1)+'%';
const monthLabel=m=>new Date(m+'-01T12:00:00Z').toLocaleDateString('en-US',{month:'short',year:'numeric',timeZone:'UTC'});
function setDesign(name){const d=designs.find(d=>d[0]===name)||designs[0];document.body.dataset.design=d[0];document.body.classList.toggle('desk-hybrid',hybridStudy);$('direction').textContent=d[2];document.querySelectorAll('[data-theme]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.theme===d[0]));history.replaceState(null,'','#'+d[0]);draw();}
for(const [id,name] of designs){const b=document.createElement('button');b.textContent=name;b.dataset.theme=id;b.onclick=()=>setDesign(id);$('designs').append(b);}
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
async function downloadPNG(){const b=$('download');b.disabled=true;b.setAttribute('aria-busy','true');try{const width=1500,canvas=document.createElement('canvas');canvas.width=width;canvas.height=1000;const ctx=canvas.getContext('2d'),c=palette();ctx.fillStyle=c.surface;ctx.fillRect(0,0,width,1000);ctx.fillStyle=c.ink;ctx.font='32px Arial';ctx.fillText('Inflation across price categories',55,55);ctx.font='21px Arial';ctx.fillText($('subtitle').textContent,55,95);let lx=55;for(const [i,key] of [...$('legend').children].entries()){ctx.strokeStyle=i?c.second:c.accent;ctx.lineWidth=3;ctx.setLineDash(i?[9,6]:[]);ctx.beginPath();ctx.moveTo(lx,125);ctx.lineTo(lx+35,125);ctx.stroke();ctx.setLineDash([]);ctx.fillText(key.textContent,lx+47,132);lx+=310;}const clone=$('chart').cloneNode(true);clone.setAttribute('xmlns','http://www.w3.org/2000/svg');const blob=new Blob([new XMLSerializer().serializeToString(clone)],{type:'image/svg+xml'}),url=URL.createObjectURL(blob);try{const img=new Image();img.src=url;await img.decode();ctx.drawImage(img,40,155,1420,510);}finally{URL.revokeObjectURL(url);}ctx.font='18px Arial';let yy=710;for(const text of [$('caption').textContent,...exportLines,$('results').innerText.replace(/\n/g,' · ')]){let line='';for(const word of text.split(' ')){if(ctx.measureText(line+word).width>1380){ctx.fillText(line,55,yy);yy+=25;line='';}line+=word+' ';}ctx.fillText(line,55,yy);yy+=30;}const png=await new Promise(resolve=>canvas.toBlob(resolve,'image/png'));if(!png)throw Error('PNG encoding failed');const u=URL.createObjectURL(png),a=document.createElement('a');a.href=u;a.download=`inflation-${$('measure').value}-${$('month').value}-${$('window').value}m-${document.body.dataset.design}.png`;a.click();setTimeout(()=>URL.revokeObjectURL(u),1000);$('status').textContent='PNG downloaded with dates, source, coverage and tail disclosure.';}catch(e){$('status').textContent='Download failed. Please try again. '+e.message;}finally{b.disabled=!current.available;b.removeAttribute('aria-busy');}};
populate();$('month').value='2026-09';$('comparison').value='2025-09';setDesign(location.hash.slice(1));
let resizeTimer;window.addEventListener('resize',()=>{clearTimeout(resizeTimer);resizeTimer=setTimeout(draw,100);});
