const designs = {loop:"Pencil loop",ribbons:"Ribbons",ledger:"Facing ledgers",book:"Open book",works:"Isometric works",lenses:"History lenses",combined:"Combined"};
// Split private investment into its two fixed-investment components and inventory change.
accounts.i.children=["residential","nonres","inventories"];
accounts.nonres.label="Nonresidential fixed investment";
accounts.residential.label="Residential fixed investment";
const values = {...series, taxes:{values:Object.fromEntries(Object.entries(series.tax.values).map(([q,v])=>[q,v-series.subsidy.values[q]]))}};
const money=v=> (v<0?"−":"")+"$"+(Math.abs(v)>=1e6?(Math.abs(v)/1e6).toFixed(2)+"T":(Math.abs(v)/1000).toFixed(1)+"B");
const val=k=>values[k].values['2026Q2'];
const $=s=>document.querySelector(s);
let design,trail,peek='';
const root=k=>k==='gdi'||(accounts.gdi.children.includes(k))?'b':'a';
function state(){
 const [d,...parts]=location.hash.slice(1).split('/');
 design=Object.hasOwn(designs,d)?d:'loop';trail=[];
 for(const k of parts){if(!(trail.length?accounts[trail.at(-1)].children:['gdp','gdi','gap']).includes(k)||!values[k])break;trail.push(k)}
}
function go(path){location.hash=[design,...path].join('/')}
function select(k){if(trail.at(-1)===k)return;go(['gdp','gdi','gap'].includes(k)?[k]:[...(trail.length?trail:[peek||'gdp']),k])}
function points(k,x,y,w,h){
 const v=Object.entries(values[k].values).sort().map(p=>p[1]),lo=Math.min(...v),delta=Math.max(...v)-lo||1;
 return v.map((n,i)=>[x+w*i/(v.length-1),y+h-h*(n-lo)/delta].join(',')).join(' ')
}
const line=(d,color,width=2,more='')=>'<path d="'+d+'" fill="none" stroke="'+color+'" stroke-width="'+width+'" '+more+'/>';
const txt=(x,y,str,cl='',anchor='middle')=>'<text x="'+x+'" y="'+y+'" class="'+cl+'" text-anchor="'+anchor+'">'+str+'</text>';
function links(id,x,y,r,side){
 const c=side==='a'?'var(--a)':'var(--b)',bg=side==='a'?'var(--wash)':'var(--second)';
 const oval=(rx,ry,yy=y,fill=bg)=>'<ellipse class="target" cx="'+x+'" cy="'+yy+'" rx="'+rx+'" ry="'+ry+'" fill="'+fill+'" stroke="'+c+'" stroke-width="2"/>';
 let shape='';
 if(design==='loop'){
 shape=oval(r,r*.88)+line('M'+(x-r+3)+' '+(y-15)+'q15 -85 '+(r+28)+' -62',c,1);
 }else if(design==='ribbons'){
 shape='<path class="target" d="M'+(x-r)+' '+(y-53)+' Q'+x+' '+(y-98)+' '+(x+r)+' '+(y-55)+' V'+(y+53)+' Q'+x+' '+(y+97)+' '+(x-r)+' '+(y+53)+'Z" fill="'+bg+'" stroke="'+c+'" stroke-width="2"/>';
 }else if(design==='ledger'||design==='book'){
 const bend=design==='book'?19:0;
 shape='<path class="target" d="M'+(x-r)+' '+(y-82)+'q'+r+' '+(-bend)+' '+(2*r)+' 0v166q-'+r+' '+(-bend)+' -'+(2*r)+' 0Z" fill="'+bg+'" stroke="'+c+'" stroke-width="2"/>';
 if(design==='ledger')shape+=line('M'+(x-r+12)+' '+(y-53)+'h'+(2*r-24),c)+line('M'+(x-r+12)+' '+(y+56)+'h'+(2*r-24),c);
 }else if(design==='works'||design==='combined'){
 shape='<path d="M'+(x-r)+' '+(y-31)+'v74a'+r+' 34 0 0 0 '+(2*r)+' 0v-74" fill="'+bg+'" stroke="'+c+'" stroke-width="2"/>'+oval(r,34,y-31);
 }else{
 shape=oval(r,r)+ '<polyline points="'+points(id,x-r*.7,y+30,r*1.4,25)+'" fill="none" stroke="'+c+'" stroke-width="2"/>';
 }
 const label=accounts[id].label;
 const words=label.length>17?label.split(/ (?=[^ ]+$)/):[label];
 const size=words[0].length>5?Math.min(28,Math.floor(r*3/Math.max(...words.map(w=>w.length)))):44;
 const name=words.map((w,i)=>'<text x="'+x+'" y="'+(y-6+i*22-(words.length-1)*10)+'" class="name" text-anchor="middle" style="font-size:'+size+'px">'+w+'</text>').join('');
 return '<g class="hub" data-k="'+id+'" role="button" tabindex="0" aria-label="Explore '+label+'">'+shape+name+txt(x,y+24+(words.length-1)*10,money(val(id)),'amt')+'</g>'
}
// Ribbon thickness at the inlet and at GDP uses one dollar scale.
function expenditureStreams(center, expanded){
 const keys=accounts.gdp.children;
 const scale=100/keys.reduce((sum,key)=>sum+Math.abs(val(key)),0);
 const start=expanded?135:24, end=center-25;
 const sourceY=[95,190,266,345];
 const colors=['#517ba5','#65a297','#ad9c6d','#ad6450'];
 let laneTop=160;
 return keys.map((key,i)=>{
   const value=val(key), width=Math.abs(value)*scale, y=sourceY[i], target=laneTop+width/2;
   laneTop+=width;
   const bend=start+(end-start)*.68, join=end-72;
   const midline=(offset)=>`M${start} ${y+offset} C${bend} ${y+offset} ${bend-50} ${target+offset} ${join} ${target+offset} H${end}`;
   const ribbon=midline(-width/2)+`v${width} H${join} C${bend-50} ${target+width/2} ${bend} ${y+width/2} ${start} ${y+width/2}Z`;
   const label=accounts[key].label+'  '+money(value);
   const negative=value<0;
   // Extrude the underside toward the viewer; the top face retains its dollar-scaled width.
   const depth=Math.min(8,2+width*.35), inset=depth*.55;
   const lip=design==='combined' ? `
     <path class="stream-lip" fill="${colors[i]}" d="${midline(width/2)} l${-inset} ${depth} H${join-inset} C${bend-50-inset} ${target+width/2+depth} ${bend-inset} ${y+width/2+depth} ${start-inset} ${y+width/2+depth}Z"/>
     <path class="stream-end" fill="${colors[i]}" d="M${start} ${y-width/2} v${width} l${-inset} ${depth} v${-width}Z"/>` : '';
   return `<g class="stream" role="button" tabindex="0" data-k="${key}" data-parent="gdp" aria-label="Explore ${accounts[key].label}, ${money(value)}">
     ${lip}<path class="target" d="${ribbon}" fill="${colors[i]}"/>
     <path d="${midline(0)}" class="current${negative?' subtract':''}"/>
     <path d="${midline(0)}" fill="none" stroke="transparent" stroke-width="${Math.max(20,width)}"/>
     ${txt(start,y-width/2-7,label,'stream-label','start')}
   </g>`;
 }).join('');
}
function draw(){
 const k=trail.at(-1),svg=$('#drawing'), a='var(--a)',b='var(--b)';
 const upstream=design==='combined' && ['c','i'].includes(trail[1]);
 const x1=335,x2=605,y=210,r=80;
 let art='<defs>'+['a','b'].map(s=>'<marker id="tip-'+s+'" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M1 1L9 5L1 9" fill="none" stroke="var(--'+s+')" stroke-width="1.4"/></marker>').join('')+'</defs>';
 if(!k){
 const routes={
 combined:['M344 146C386 52 547 31 586 119','M596 286C547 375 397 395 356 313'],
 loop:['M345 130C400 40 530 40 593 130','M596 289C530 385 406 385 345 289'],
 ribbons:['M280 157C355 66 477 72 528 132S640 226 679 177','M663 266C583 349 478 337 425 276S323 200 272 244'],
 ledger:['M375 117H565','M565 306H375'],
 book:['M367 136Q467 55 572 135','M573 287Q470 365 366 289'],
 works:['M357 174l115 -68 111 66','M593 261l-122 70 -123 -68'],
 lenses:['M348 122C425 64 531 69 589 122','M588 299Q469 378 349 298']
 }[design];
 art+='<g transform="translate(65 0)">';
 if(design==='book')art+=line('M470 115v198','var(--b)',1);
 if(design==='works')art+='<path d="M174 240l295 -166 295 166 -295 165Z" fill="#d6deed"/>';
 routes.forEach((p,i)=>{
   const c=i?b:a;
   if(design==='combined'){
     const arrow='ribbon-tip-'+i;
     art+=`<defs><marker id="${arrow}" markerUnits="userSpaceOnUse" orient="auto" viewBox="0 0 32 42" markerWidth="32" markerHeight="42" refX="2" refY="21"><path d="M0 0L32 21L0 42Z" fill="${c}"/></marker></defs>`;
     art+=line(p,i?'var(--second)':'var(--wash)',18,`marker-end="url(#${arrow})"`);
     art+=line(p,c,2,'class="loop-current"');
   }else{
     if(design==='ribbons')art+=line(p,i?'var(--second)':'var(--wash)',22);
     art+=line(p,c,2,'marker-end="url(#tip-'+(i?'b':'a')+')"');
   }
 });
 if(design==='combined'){
   art+=txt(470,39,'Spending creates incomes','loop-caption');
   art+=txt(470,389,'Incomes create spending','loop-caption');
 }
 art+='</g>'+expenditureStreams(x1+65,false)+links('gdp',x1+65,y,r,'a')+links('gdi',x2+65,y,r,'b');
 }else if(upstream){
   art+=riverDiagram(k);
 }else{
 const side=trail[0]==='gdi'?'b':'a';
 art+=k==='gdp'?expenditureStreams(640,true)+links(k,640,210,108,side):links(k,365,210,108,side);
 }
 const parent=k||peek;
 if(!upstream && parent && parent!=='gap' && parent!=='gdp'){
 const kids=accounts[parent].children.filter(ch=>values[ch]),left=!k&&parent==='gdp',side=trail[0]==='gdi'||parent==='gdi'?'b':'a';
 const tx=k?635:left?26:764,inner=k?473:left?255:745,tip=k?615:left?202:762;
 kids.forEach((ch,i)=>{const yy=210+(i-(kids.length-1)/2)*(k?70:63);
 art+=line('M'+inner+' 210C'+(inner+tip)/2+' 210 '+(inner+tip)/2+' '+yy+' '+tip+' '+yy,'var(--'+side+')',1.25);
 art+='<g data-k="'+ch+'" tabindex="0" role="button" aria-label="Explore '+accounts[ch].label+'"><rect class="target" x="'+(tx-8)+'" y="'+(yy-26)+'" width="194" height="53" fill="var(--paper)"/>'+txt(tx,yy-2,accounts[ch].label,'branch','start')+'<polyline points="'+points(ch,tx,yy+5,106,16)+'" stroke="var(--'+side+')" stroke-width="1.5" fill="none"/></g>';
 });
 }
 svg.classList.toggle('zoomed',Boolean(k));
 svg.innerHTML=art;
 svg.querySelectorAll('[data-river]').forEach(g=>{
   g.onclick=()=>go([...trail,...g.dataset.river.split('/')]);
   g.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();g.onclick()}};
 });
 svg.querySelectorAll('[data-k]').forEach(g=>{
 g.onclick=()=>g.dataset.parent?go([g.dataset.parent,g.dataset.k]):select(g.dataset.k);
 g.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();g.onclick()}};
 if(!k && g.classList.contains('hub'))g.onpointerenter=e=>{if(e.pointerType==='mouse'&&peek!==g.dataset.k){peek=g.dataset.k;draw()}};
 });
}
function button(text,fn){const b=document.createElement('button');b.textContent=text;b.onclick=fn;return b}
function render(){
 state();peek='';document.body.dataset.study=design;
 $('#studies').innerHTML=Object.entries(designs).map(([id,n])=>'<a href="#'+id+'" '+(design===id?'aria-current="page"':'')+'>'+n+'</a>').join('');
 const cb=$('#crumb');cb.replaceChildren();
 if(trail.length){cb.append(button('Both accounts',()=>go([])));trail.forEach((k,i)=>cb.append(' › ',i===trail.length-1?accounts[k].label:button(accounts[k].label,()=>go(trail.slice(0,i+1)))))}
 const k=trail.at(-1);
 if(design==='combined' && k==='i'){
   const picker=document.createElement('div');picker.id='river-views';picker.setAttribute('role','group');picker.setAttribute('aria-label','Investment mockups');
   for(const [id,name] of Object.entries(riverViews)){
     const b=button(name,()=>{riverView=id;render();$('#river-views [aria-pressed=true]').focus()});
     b.setAttribute('aria-pressed',String(riverView===id));picker.append(b);
   }
   cb.append(picker);
 }
 draw();
 const t=$('#touch');t.replaceChildren();
 if(!k){t.append(button('Explore GDP',()=>go(['gdp'])),button('Outline GDI',()=>{peek='gdi';draw()}))}
 else{for(const child of accounts[k].children.filter(v=>values[v]&&k!=='gap'))t.append(button(accounts[child].label,()=>select(child)))}
 if(design==='combined'){
   const toggle=button('Pause motion',()=>{motionPaused=!motionPaused;syncMotion()});
   toggle.id='motion-toggle';t.append(toggle);syncMotion();
 }
 const charts=$('#charts');charts.replaceChildren();
 const keys=k?[k,...(k==='gap'?[]:accounts[k].children.filter(ch=>values[ch]))]:['gdp','gdi','gap'];
 for(const key of keys){
 const el=document.createElement('button');el.className='chart';el.disabled=k===key;
 el.onclick=()=>select(key);
 const color=trail[0]==='gdi'||root(key)==='b'?'var(--b)':'var(--a)';
 el.innerHTML='<h2>'+accounts[key].label+'</h2><strong>'+money(val(key))+'</strong><span class="range">Range '+money(Math.min(...Object.values(values[key].values)))+' to '+money(Math.max(...Object.values(values[key].values)))+'</span><svg viewBox="0 0 220 86" preserveAspectRatio="none" role="img" aria-label="Quarterly history, independently scaled"><polyline points="'+points(key,3,7,214,68)+'" stroke="'+color+'" fill="none" stroke-width="2" vector-effect="non-scaling-stroke"/></svg><div class="axis"><span>2019 Q1</span><span>2026 Q2</span></div>';
 charts.append(el);
 }
}
$('#scene').onpointerleave=()=>{if(!trail.length&&peek){peek='';draw()}};
const motionSetting=matchMedia('(prefers-reduced-motion: reduce)');
let motionPaused=motionSetting.matches;
function syncMotion(){
 document.body.classList.toggle('motion-paused',motionPaused);
 const toggle=$('#motion-toggle');
 if(toggle)toggle.textContent=motionPaused?'Play motion':'Pause motion';
}
motionSetting.addEventListener('change',()=>{motionPaused=motionSetting.matches;syncMotion()});
addEventListener('hashchange',render);
addEventListener('keydown',e=>{if(e.key==='Escape'){if(trail.length)go(trail.slice(0,-1));else{peek='';draw()}}});
render();
