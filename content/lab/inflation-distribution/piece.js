/* One-dimensional R density.default compatibility. No network or random state.
 * R 4.4 coordinate rule (old.coords=FALSE), linear binning, circular correlation,
 * n=512, ext=4, bw.nrd0. Direct correlation equals R's FFT correlation without
 * requiring a separate FFT library. Quantiles use R type 7, inclusive trim.
 */
const InflationMath = (() => {
  const kernels = ['gaussian','epanechnikov','rectangular','triangular','biweight','cosine','optcosine'];
  function quantile(a, p) { const h=(a.length-1)*p, i=Math.floor(h); return a[i]+(h-i)*((a[i+1]??a[i])-a[i]); }
  function retained(values, trim) {
    if (!Number.isInteger(trim)||trim<0||trim>50) throw Error('Tail exclusion must be an integer from 0 to 50.');
    if (!values.length || values.some(x=>!Number.isFinite(x))) throw Error('Missing published category values.');
    const a=values.slice().sort((a,b)=>a-b), lo=quantile(a,trim/100),hi=quantile(a,1-trim/100);
    return {values:a.filter(x=>x>=lo&&x<=hi),lo,hi};
  }
  function bandwidth(a) {
    if(a.length<2) throw Error('At least two retained categories are required.');
    const mean=a.reduce((s,x)=>s+x,0)/a.length;
    const sd=Math.sqrt(a.reduce((s,x)=>s+(x-mean)**2,0)/(a.length-1));
    let lo=Math.min(sd,(quantile(a,.75)-quantile(a,.25))/1.34);
    if(!lo) lo=sd||Math.abs(a[0])||1;
    return .9*lo*a.length**(-.2);
  }
  function kernelValue(z,bw,kernel) {
    let a,u;
    switch(kernel) {
      case 'gaussian': return Math.exp(-.5*(z/bw)**2)/(Math.sqrt(2*Math.PI)*bw);
      case 'rectangular': a=bw*Math.sqrt(3); return Math.abs(z)<a?.5/a:0;
      case 'triangular': a=bw*Math.sqrt(6); u=Math.abs(z)/a; return u<1?(1-u)/a:0;
      case 'epanechnikov': a=bw*Math.sqrt(5);u=Math.abs(z)/a;return u<1?.75*(1-u*u)/a:0;
      case 'biweight': a=bw*Math.sqrt(7);u=Math.abs(z)/a;return u<1?15/16*(1-u*u)**2/a:0;
      case 'cosine': a=bw/Math.sqrt(1/3-2/Math.PI**2);return Math.abs(z)<a?(1+Math.cos(Math.PI*z/a))/(2*a):0;
      case 'optcosine': a=bw/Math.sqrt(1-8/Math.PI**2);return Math.abs(z)<a?Math.PI/4*Math.cos(Math.PI*z/(2*a))/a:0;
      default: throw Error('Unsupported density kernel.');
    }
  }
  function density(values,kernel='gaussian',from,to) {
    if(!kernels.includes(kernel)) throw Error('Unsupported density kernel.');
    const a=values.slice().sort((x,y)=>x-y);
    if(a.some(x=>!Number.isFinite(x))) throw Error('Missing published category values.');
    const bw=bandwidth(a), n=512;
    from=from??a[0]-3*bw; to=to??a[a.length-1]+3*bw;
    if(!Number.isFinite(from)||!Number.isFinite(to)||!(to>from)) throw Error('Invalid density domain.');
    const lo=from-4*bw,up=to+4*bw, step=(up-lo)/(n-1), bins=new Float64Array(2*n),k=new Float64Array(2*n);
    a.forEach(x=>{const pos=(x-lo)/step,i=Math.floor(pos),f=pos-i;
      if(i>=0&&i<n) bins[i]+=(1-f)/a.length;
      if(i+1>=0&&i+1<n) bins[i+1]+=f/a.length;
    });
    for(let i=0;i<2*n;i++) k[i]=kernelValue((i<=n?i:i-2*n)*step,bw,kernel);
    const y=new Float64Array(n);
    for(let i=0;i<n;i++){let s=0; for(let j=0;j<n;j++) if(bins[j]) s+=bins[j]*k[(j-i+2*n)%(2*n)]; y[i]=Math.max(0,s);}
    const xout=[],yout=[];
    for(let i=0;i<n;i++){const x=from+(to-from)*i/(n-1),pos=(x-lo)/step,j=Math.floor(pos),f=pos-j;
      xout.push(x);yout.push(y[j]+f*(y[j+1]-y[j]));}
    return {x:xout,y:yout,bw};
  }
  return {kernels,quantile,retained,bandwidth,density};
})();
if(typeof module!=='undefined'&&module.exports) module.exports=InflationMath;

if(typeof document!=='undefined') (()=>{
'use strict';
const $=id=>document.getElementById(id), labelMonth=m=>new Date(m+'-01T12:00:00Z').toLocaleDateString('en-US',{month:'long',year:'numeric',timeZone:'UTC'});
const horizon=k=>k===12?'12-month change':`${k}-month, annualized`,dash=['','9 5','2 5'];
let dataset,metadata,state,results=[],tableRows=[],page=0,svgNode;
const notices=[];
function status(text){$('action-status').textContent=text;}
function monthBefore(m,n){const d=new Date(m+'-01T12:00:00Z');d.setUTCMonth(d.getUTCMonth()-n);return d.toISOString().slice(0,7);}
function initial(){const months=dataset.measures.CPI.months,latest=months[months.length-1];return {v:1,measure:'CPI',trim:3,kernel:'gaussian',palette:'site',periods:[{slot:0,date:latest,k:1},{slot:1,date:monthBefore(latest,12),k:1}]};}
function readState(){
 let s=initial();if(!location.hash)return s;
 try{
 const r=JSON.parse(decodeURIComponent(location.hash.slice(1)));
 if(r.v!==1)throw Error('Unsupported link version');
 if(['CPI','PCE'].includes(r.measure))s.measure=r.measure;else notices.push('Unsupported price index; CPI selected.');
 if(Number.isInteger(r.trim)&&r.trim>=0&&r.trim<=50)s.trim=r.trim;else notices.push('Unsupported tail exclusion; 3% selected.');
 if(InflationMath.kernels.includes(r.kernel))s.kernel=r.kernel;else notices.push('Unsupported kernel; Gaussian selected.');
 const palettes=Array.from($('palette').options,o=>o.value);if(palettes.includes(r.palette))s.palette=r.palette;else notices.push('Unsupported palette; Working Questions selected.');
 if(Array.isArray(r.periods)&&r.periods.length>=1&&r.periods.length<=3){
 const slots=new Set();s.periods=r.periods.map((p,i)=>{
 let slot=Number.isInteger(p.slot)&&p.slot>=0&&p.slot<=2&&!slots.has(p.slot)?p.slot:i;while(slots.has(slot))slot=(slot+1)%3;slots.add(slot);
 let date=typeof p.date==='string'&&/^\d{4}-(0[1-9]|1[0-2])$/.test(p.date)?p.date:s.periods[0].date;
 let k=[1,3,6,12].includes(p.k)?p.k:1;
 if(date!==p.date||k!==p.k)notices.push(`Period ${slot+1} contained an unsupported setting; a supported default was selected.`);
 return {slot,date,k};});
 }else notices.push('Unsupported comparison list; default periods selected.');
 }catch(e){notices.push('This comparison link could not be read. Default settings selected.');}
 return s;
}
function saveState(){const url=new URL(location.href);url.hash=encodeURIComponent(JSON.stringify(state));history.pushState(null,'',url);}
function change(fn){fn();page=0;saveState();render();}
function colors(){if(state.palette==='site'){const css=getComputedStyle(document.body);return ['--chart-navy','--inflation-series-green','--inflation-series-coral'].map((v,i)=>css.getPropertyValue(v).trim()||['#2c3254','#2f8065','#b64c2e'][i]);}
 const p=d3['scheme'+state.palette];return Array.isArray(p[0])?p[3]:p.slice(0,3);}
function lineKey(slot,color){const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('class','line-key');svg.setAttribute('viewBox','0 0 32 12');svg.setAttribute('width','32');svg.setAttribute('height','12');svg.setAttribute('aria-hidden','true');const line=document.createElementNS(svg.namespaceURI,'line');Object.entries({x1:0,y1:6,x2:32,y2:6,stroke:color,'stroke-width':3,'stroke-dasharray':dash[slot]}).forEach(([k,v])=>line.setAttribute(k,v));svg.append(line);return svg;}
function slice(p){const m=dataset.measures[state.measure],i=m.months.indexOf(p.date),values=i<0?null:m.rates[String(p.k)][i];
 if(!values)return {p,available:false,missing:m.categories.length,reason:'No published category changes are available for this date and window.',values:m.categories.map(()=>null)};
 const missing=values.filter(v=>!Number.isFinite(v)).length;
 if(missing)return {p,available:false,missing,reason:`${missing} of ${m.categories.length} categories lack a required published endpoint. No distribution has been estimated for this selection.`,values};
 const trimmed=InflationMath.retained(values,state.trim);return {p,available:true,missing:0,values,trimmed};}
function latestSupported(k){const m=dataset.measures[state.measure],n=m.missing[String(k)];for(let i=n.length-1;i>=0;i--)if(n[i]===0)return m.months[i];return null;}
function renderControls(){
 document.querySelectorAll('input[name=measure]').forEach(n=>n.checked=n.value===state.measure);$('trim').value=state.trim;$('kernel').value=state.kernel;$('palette').value=state.palette;
 $('smoothing').textContent=$('kernel').selectedOptions[0].textContent+' smoothing';
 const parent=$('periods');parent.replaceChildren();const cs=colors(),m=dataset.measures[state.measure];
 state.periods.forEach((p,index)=>{
 const r=results[index],field=document.createElement('fieldset');field.className='period';
 const legend=document.createElement('legend');legend.append(lineKey(p.slot,cs[p.slot]),document.createTextNode(`Period ${p.slot+1}`));field.append(legend);
 const make=(label,id,options,value,update)=>{const wrap=document.createElement('div');wrap.className='field';const l=document.createElement('label');l.htmlFor=id;l.textContent=label;const select=document.createElement('select');select.id=id;options.forEach(([v,t])=>{const o=document.createElement('option');o.value=v;o.textContent=t;select.append(o);});select.value=value;select.onchange=()=>{change(()=>update(select.value));$(id)?.focus();};wrap.append(l,select);field.append(wrap);};
 const months=m.months.slice().reverse();if(!months.includes(p.date))months.unshift(p.date);
 make('Month',`month-${p.slot}`,months.map(date=>{const i=m.months.indexOf(date);return [date,labelMonth(date)+(i<0||m.missing[String(p.k)][i]>0?' — unavailable':'')];}),p.date,v=>p.date=v);
 make('Change window',`window-${p.slot}`,[1,3,6,12].map(k=>[String(k),horizon(k)]),String(p.k),v=>p.k=+v);
 if(!r.available){const note=document.createElement('p');note.className='period-note';note.textContent='Unavailable for this window. Published category endpoints are incomplete.';field.append(note);const latest=latestSupported(p.k);if(latest){const recover=document.createElement('button');recover.type='button';recover.textContent=`Use ${labelMonth(latest)}`;recover.onclick=()=>{change(()=>p.date=latest);$(`month-${p.slot}`).focus();};field.append(recover);}}
 if(index>0){const remove=document.createElement('button');remove.type='button';remove.className='remove';remove.textContent='Remove comparison';remove.setAttribute('aria-label',`Remove Period ${p.slot+1}`);remove.onclick=()=>{change(()=>state.periods.splice(index,1));$('add').focus();};field.append(remove);}
 parent.append(field);
 });$('add').disabled=state.periods.length===3;
}
function renderLedger(){const parent=$('ledger');parent.replaceChildren();const cs=colors(),m=dataset.measures[state.measure];const seen=new Map();
 results.forEach(r=>{const key=`${r.p.date}/${r.p.k}`,old=seen.get(key);seen.set(key,r.p.slot);
 const line=document.createElement('p');line.append(lineKey(r.p.slot,cs[r.p.slot]),document.createTextNode(` Period ${r.p.slot+1}: ${labelMonth(r.p.date)}, ${horizon(r.p.k)}`));parent.append(line);
 if(old!==undefined){r.duplicate=true;const note=document.createElement('p');note.className='message';note.textContent=`Period ${r.p.slot+1} matches Period ${old+1}. Choose another month or change window.`;parent.append(note);return;}
 const note=document.createElement('p');note.className='message';
 if(!r.available)note.textContent=r.reason;
 else {const n=r.trimmed.values.length;note.textContent=`${n} of ${m.categories.length} categories retained; ${m.categories.length-n} trimmed; 0 missing.`;
 if(n<2||r.trimmed.values[0]===r.trimmed.values[n-1]){r.densityError=true;note.textContent+=' A density cannot be estimated at this setting. Reduce tail exclusion or choose another period.';}}
 parent.append(note);
 });
}
function renderChart(){const host=$('chart');host.replaceChildren();svgNode=null;
 const valid=results.filter(r=>r.available&&!r.duplicate&&!r.densityError),w=Math.max(240,host.clientWidth),h=host.clientHeight;
 if(!valid.length){const box=document.createElement('div');box.className='empty-chart';const heading=document.createElement('strong');heading.textContent='Distribution unavailable';const p=document.createElement('p');p.textContent=results.some(r=>r.available&&!r.duplicate)?'No distribution has been estimated for this selection. Reduce tail exclusion or choose another period.':'No distribution has been estimated for this selection. Choose a supported date using the period controls.';box.append(heading,p);host.append(box);return;}
 // ggplot's default trim=FALSE estimates all groups over the pooled retained range.
 let from=Infinity,to=-Infinity;valid.forEach(r=>{from=Math.min(from,r.trimmed.values[0]);to=Math.max(to,r.trimmed.values[r.trimmed.values.length-1]);});
 valid.forEach(r=>r.curve=InflationMath.density(r.trimmed.values,state.kernel,from,to));
 const span=to-from,pad=span*.035,margin={top:27,right:14,bottom:56,left:w<400?48:58};
 const x=d3.scaleLinear().domain([Math.min(0,from-pad),Math.max(0,to+pad)]).range([margin.left,w-margin.right]);
 const y=d3.scaleLinear().domain([0,d3.max(valid,r=>d3.max(r.curve.y))*1.06]).nice().range([h-margin.bottom,margin.top]);
 const svg=d3.select(host).append('svg').attr('viewBox',`0 0 ${w} ${h}`).attr('role','img').attr('aria-labelledby','density-description');
 svg.append('title').attr('id','density-description').text(`${state.measure}, equal category weights. ${valid.map(r=>`${labelMonth(r.p.date)} ${horizon(r.p.k)}`).join('; ')}. ${state.trim}% excluded from each tail; ${state.kernel} kernel. X axis price change in percent. Y axis density per unit decimal rate.`);
 svg.append('rect').attr('width',w).attr('height',h).attr('fill','white');
 const grid=svg.append('g').attr('transform',`translate(${margin.left},0)`).call(d3.axisLeft(y).ticks(4).tickSize(-(w-margin.left-margin.right)).tickFormat(''));grid.select('.domain').remove();
 svg.append('g').attr('transform',`translate(0,${h-margin.bottom})`).call(d3.axisBottom(x).ticks(w<400?4:6).tickFormat(d3.format('.0%')));
 svg.append('g').attr('transform',`translate(${margin.left},0)`).call(d3.axisLeft(y).ticks(4).tickSize(0));
 svg.append('line').attr('x1',x(0)).attr('x2',x(0)).attr('y1',margin.top).attr('y2',h-margin.bottom).attr('stroke','#12365a').attr('stroke-width',1);
 svg.append('text').attr('x',margin.left).attr('y',15).text('Density');
 svg.append('text').attr('x',(w+margin.left-margin.right)/2).attr('y',h-12).attr('text-anchor','middle').text('Price change (%)');
 const cs=colors(),line=d3.line().x(d=>x(d[0])).y(d=>y(d[1]));
 valid.forEach(r=>svg.append('path').attr('class','density-line').attr('data-slot',r.p.slot).attr('d',line(r.curve.x.map((v,i)=>[v,r.curve.y[i]]))).attr('fill','none').attr('stroke',cs[r.p.slot]).attr('stroke-width',2.8).attr('stroke-dasharray',dash[r.p.slot]));
 svgNode=svg.node();
}
function buildRows(){const m=dataset.measures[state.measure];tableRows=[];results.forEach(r=>m.categories.forEach((c,i)=>{const v=r.values[i];let status;
 if(!Number.isFinite(v))status='Missing published endpoint';else if(!r.available)status='Available rate; full slice unavailable';else status=v>=r.trimmed.lo&&v<=r.trimmed.hi?'Retained':'Excluded by tail quantile';
 tableRows.push({period:r.p.slot+1,measure:state.measure,month:r.p.date,horizon_months:r.p.k,category_id:c.id,category:c.name,rate_decimal:Number.isFinite(v)?v:null,status,duplicate_comparison:!!r.duplicate});}));renderTable();}
function renderTable(){const count=50,pages=Math.max(1,Math.ceil(tableRows.length/count));page=Math.min(page,pages-1);$('observations').replaceChildren();tableRows.slice(page*count,(page+1)*count).forEach(r=>{const tr=document.createElement('tr');[String(r.period),r.category,r.rate_decimal===null?'Unavailable':(r.rate_decimal*100).toFixed(4),r.status].forEach(v=>{const td=document.createElement('td');td.textContent=v;tr.append(td);});$('observations').append(tr);});$('page-count').textContent=`Page ${page+1} of ${pages}`;$('prev').disabled=page===0;$('next').disabled=page===pages-1;$('table-summary').textContent=`${tableRows.length} category-period observations. Display values are rounded; downloaded data retain full precision.`;}
function render(){results=state.periods.map(slice);renderControls();renderLedger();renderChart();buildRows();$('chart-title').textContent=state.measure+' price-category distributions';
 const sources=metadata.sources;$('vintages').textContent=['CPI','PCE'].map(m=>`${m} data through ${labelMonth(sources[m].reference_month)}`).join(' · ');
 $('source').textContent=`Source: ${state.measure==='CPI'?'BLS CPI':'BEA PCE'}; retrieved ${sources[state.measure].retrieved_utc.slice(0,10)}. Calculations by Mike Konczal.`;
 $('chart-note').textContent=(!svgNode?`Tail exclusion setting: ${state.trim}% from each tail. No distribution estimated. `:(state.trim?`Lower ${state.trim}% and upper ${state.trim}% excluded separately for each period before smoothing. `:'No tail exclusion. '))+`Categories receive equal weight. ${$('kernel').selectedOptions[0].textContent} kernel. No interpolation.`;
 $('notice').textContent=notices.join(' ');$('png').disabled=!svgNode;
 $('mapping-details').textContent=`Approved CPI basket: ${sources.CPI.expected_categories} unique series; ${sources.CPI.structural_exclusions.length} original names structurally unmatched. Approved PCE basket: ${sources.PCE.expected_categories} unique series; ${sources.PCE.structural_exclusions.length} original labels unmatched. See metadata for all names and exact independent source run IDs.`;
}
function download(blob,name){const url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);}
function filename(ext){return `inflation-${state.measure.toLowerCase()}-${state.periods.map(p=>p.date).join('-')}.${ext}`;}
async function png(){if(!svgNode)return;const button=$('png');button.disabled=true;status('Preparing PNG…');try{
 const clone=svgNode.cloneNode(true),original=svgNode.querySelectorAll('*'),nodes=clone.querySelectorAll('*');
 original.forEach((node,i)=>{const style=getComputedStyle(node);['fill','stroke','stroke-width','stroke-dasharray','font-size','font-weight','text-anchor'].forEach(key=>nodes[i].style.setProperty(key,style.getPropertyValue(key)));nodes[i].style.fontFamily='Arial, sans-serif';});
 const view=svgNode.viewBox.baseVal,w=1200,plotH=view.height*w/view.width;
 const ns='http://www.w3.org/2000/svg',out=document.createElementNS(ns,'svg');out.setAttribute('xmlns',ns);out.setAttribute('width',w);out.setAttribute('height',plotH+310);out.setAttribute('viewBox',`0 0 ${w} ${plotH+310}`);
 const bg=document.createElementNS(ns,'rect');bg.setAttribute('width','100%');bg.setAttribute('height','100%');bg.setAttribute('fill','white');out.append(bg);
 function text(value,y,size=19){const n=document.createElementNS(ns,'text');n.setAttribute('x',35);n.setAttribute('y',y);n.setAttribute('font-size',size);n.setAttribute('font-family','Arial, sans-serif');n.setAttribute('fill','#12365a');n.textContent=value;out.append(n);}
 text($('chart-title').textContent,40,30);let cursor=76;results.forEach(r=>{text(`Period ${r.p.slot+1}: ${labelMonth(r.p.date)}, ${horizon(r.p.k)}; ${r.available?r.trimmed.values.length+' retained of '+r.values.length:r.missing+' missing; unavailable'}${r.duplicate?'; duplicate':''}`,cursor,18);cursor+=27;});
 clone.setAttribute('x',20);clone.setAttribute('y',cursor+10);clone.setAttribute('width',w-40);clone.setAttribute('height',plotH);out.append(clone);
 text(`${state.trim}% from each tail; ${state.kernel} kernel; equal category weights; no interpolation.`,cursor+plotH+40,18);
 text(`${$('source').textContent}`,cursor+plotH+69,17);text($('vintages').textContent,cursor+plotH+96,17);
 const serialized=new XMLSerializer().serializeToString(out),url=URL.createObjectURL(new Blob([serialized],{type:'image/svg+xml'}));
 try{const image=new Image();await new Promise((resolve,reject)=>{image.onload=resolve;image.onerror=()=>reject(Error('PNG rendering failed'));image.src=url;});const canvas=document.createElement('canvas');canvas.width=w;canvas.height=plotH+310;canvas.getContext('2d').drawImage(image,0,0);const blob=await new Promise(resolve=>canvas.toBlob(resolve,'image/png'));if(!blob)throw Error('PNG encoding failed');download(blob,filename('png'));}finally{URL.revokeObjectURL(url);}
 status('PNG downloaded.');
 }catch(e){status('PNG could not be exported. Try again or download the selected data.');}finally{button.disabled=!svgNode;}}
try{
 if(typeof d3==='undefined')throw Error('Local D3 missing');
 dataset=JSON.parse($('distribution-data').textContent);metadata=JSON.parse($('metadata-data').textContent);
 if(dataset.schema!==1||metadata.schema!==1||metadata.interpolation!==false)throw Error('Unsupported data contract');
 for(const m of ['CPI','PCE']){const d=dataset.measures[m];if(d.categories.length!==metadata.sources[m].expected_categories)throw Error('Basket count mismatch');for(const k of [1,3,6,12])if(d.rates[k].length!==d.months.length||d.rates[k].some(v=>v.length!==d.categories.length))throw Error('Corrupt category slices');}
 state=readState();render();
 document.querySelectorAll('input[name=measure]').forEach(input=>input.onchange=()=>change(()=>{state.measure=input.value;notices.length=0;notices.push('Selected months are preserved. Unsupported date/window combinations remain unavailable until you choose another month.');}));
 $('add').onclick=()=>{const slot=[0,1,2].find(n=>!state.periods.some(p=>p.slot===n)),last=state.periods[0];change(()=>state.periods.push({slot,date:monthBefore(last.date,slot===2?48:12),k:last.k}));$(`month-${slot}`).focus();};
 $('trim').onchange=()=>{const raw=$('trim').value,v=Number(raw);if(raw===''||!Number.isInteger(v)||v<0||v>50){$('trim-error').textContent='Enter a whole percentage from 0 to 50.';$('trim').setAttribute('aria-invalid','true');return;}$('trim-error').textContent='';$('trim').removeAttribute('aria-invalid');change(()=>state.trim=v);};
 $('trim').onkeydown=e=>{if(e.key==='Enter')$('trim').onchange();};
 $('kernel').onchange=()=>change(()=>state.kernel=$('kernel').value);$('palette').onchange=()=>change(()=>state.palette=$('palette').value);
 $('prev').onclick=()=>{page--;renderTable();};$('next').onclick=()=>{page++;renderTable();};
 $('csv').onclick=()=>{try{download(new Blob([d3.csvFormat(tableRows)],{type:'text/csv;charset=utf-8'}),filename('csv'));status('Selected data downloaded, with retained, excluded and missing values identified.');}catch(e){status('Data download failed. Try again or use the full frozen data link below.');}};
 $('png').onclick=png;
 $('copy').onclick=async()=>{const url=new URL(location.href);url.hash=encodeURIComponent(JSON.stringify(state));try{await navigator.clipboard.writeText(url.href);status('Comparison link copied.');}catch(e){$('link-fallback').hidden=false;$('link-fallback').value=url.href;$('link-fallback').focus();$('link-fallback').select();status('Copy is unavailable here. Select and copy the link above.');}};
 window.addEventListener('popstate',()=>{notices.length=0;state=readState();page=0;render();});
 new ResizeObserver(()=>renderChart()).observe($('chart'));
 window.inflationLab={getState:()=>JSON.parse(JSON.stringify(state)),getResults:()=>results,getRows:()=>tableRows};
}catch(e){$('chart').textContent='The chart data could not be loaded. Reload this page or download the frozen data below. No distribution has been estimated.';$('notice').textContent='Distribution unavailable: category mapping or data needs review.';['add','png','csv','copy','trim','kernel','palette'].forEach(id=>$(id).disabled=true);}
})();
