const el = id => document.getElementById(id);
const end = CPI.dates.length - 1, start = end - 17;
const indices = Array.from({length:18}, (_,i)=>start+i);
const stamp = (i,short=false) => new Date(CPI.dates[i]+'T12:00:00Z').toLocaleDateString('en-US',{month:'short',...(short?{}:{year:'numeric'}),timeZone:'UTC'});
const colors = ['#dbac55','#ee9375','#344977','#d96b53','#54967c'];
const shades = ['#3e658e','#ca8851','#619684','#8d719e','#af9441','#9fa7ad'];
const roots = CPI.parts.map((p,i)=>({...p,color:colors[i]}));
const monthly = (s,i) => Number.isFinite(s.values[i])?s.values[i]/12:null;
const format = (v,d=3) => Number.isFinite(v)?(v>0?'+':'')+v.toFixed(d).replace('-','−'):'Unavailable';
const unit = (v,u,d) => format(v,d)+(Number.isFinite(v)?' '+u:'');
const query = new URLSearchParams(location.hash.slice(1));
let month = CPI.dates.indexOf(query.get('month')+'-01');
if(month<start)month=end;
let parent = roots.findIndex(p=>p.name===query.get('part')), item=-1, timer;
function series(){
  if(parent<0)return roots;
  const p=roots[parent];
  const children=p.children.map((c,i)=>({...c,color:shades[i]}));
  const values=p.values.map((v,j)=>v==null||children.some(c=>c.values[j]==null)?null:
    Number((v-children.reduce((total,c)=>total+c.values[j],0)).toFixed(6)));
  return [...children,{name:'Balance',values,color:'#9fa7ad'}];
}
item=parent<0?-1:series().findIndex(c=>c.name===query.get('item'));
function sum(values){return values.every(Number.isFinite)?values.reduce((a,b)=>a+b,0):null}
const W=560, left=46, right=9, step=(W-left-right)/indices.length;
const x=j=>left+(j-start+.5)*step;
const text=(a,b,s,anchor='start')=>'<text x="'+a+'" y="'+b+'" text-anchor="'+anchor+'" fill="#465374" font-size="13">'+s+'</text>';
const rule=(x,y,X,Y,color)=>'<path d="M'+x+' '+y+'L'+X+' '+Y+'" fill="none" stroke="'+color+'"/>';
function path(indices,get,y){
  let pen=false,d='';
  for(const j of indices){
    const v=get(j);if(v==null){pen=false;continue}
    d+=(pen?'L':'M')+x(j)+' '+y(v)+' ';pen=true;
  }
  return d;
}
function chart(stack, list){
  const H=stack?184:126, bottom=H-25;
  const vals=indices.map(j=>list.map(s=>monthly(s,j)));
  const domain=stack?vals.filter(row=>row.every(Number.isFinite)).flatMap(row=>[
    sum(row.map(v=>Math.max(0,v))),sum(row.map(v=>Math.min(0,v)))]):indices.map(j=>CPI.headline[j]).filter(Number.isFinite);
  const hi=Math.max(.1,Math.ceil(10*Math.max(...domain))/10),lo=Math.min(0,Math.floor(10*Math.min(...domain))/10);
  const y=v=>bottom-(v-lo)*(bottom-12)/(hi-lo);
  let body='<rect x="'+(x(month)-step/2)+'" y="6" width="'+step+'" height="'+(bottom-4)+'" fill="#dce3f1"/>';
  for(const tick of new Set([hi,0,lo]))body+=rule(left,y(tick),W-right,y(tick),tick===0?'#818da7':'#d1d8e4')+text(left-6,y(tick)+4,tick.toFixed(1),'end');
  if(!stack)body+='<path d="'+path(indices,j=>CPI.headline[j],y)+'" fill="none" stroke="#263a6c" stroke-width="3"/>';
  indices.forEach((j,k)=>{
    const label=stamp(j);
    body+='<rect x="'+(x(j)-step/2)+'" y="4" width="'+step+'" height="'+bottom+'" fill="transparent" data-month="'+j+'"><title>'+label+'</title></rect>';
    if(stack&&vals[k].every(Number.isFinite)){
      let up=0,down=0;
      vals[k].forEach((v,i)=>{
        const base=v>=0?up:down;if(v>=0)up+=v;else down+=v;
        body+='<rect x="'+(x(j)-step*.36)+'" y="'+Math.min(y(base),y(base+v))+'" width="'+step*.72+'" height="'+Math.abs(y(base)-y(base+v))+'" fill="'+list[i].color+'" opacity="'+(item<0||item===i?1:.38)+'" data-month="'+j+'" data-index="'+i+'"><title>'+label+' · '+list[i].name+' '+unit(v,'pp')+'</title></rect>';
      });
    }else if(!stack&&CPI.headline[j]!=null){
      body+='<circle cx="'+x(j)+'" cy="'+y(CPI.headline[j])+'" r="'+(j===month?5:2.4)+'" fill="#263a6c" data-month="'+j+'"><title>'+label+' · '+unit(CPI.headline[j],'% ',2)+'</title></circle>';
    }else body+=text(x(j),bottom-4,'×','middle');
    if(k===0||k===17||k%4===0&&k<16)body+=text(x(j),H-4,stamp(j,true)+(k===0||CPI.dates[j].includes('-01-')?' ’'+CPI.dates[j].slice(2,4):''),'middle');
  });
  return '<svg viewBox="0 0 '+W+' '+H+'" aria-label="'+(stack?'Monthly component contributions':'Monthly headline inflation')+'">'+body+'</svg>';
}
function spark(s){
  const vals=indices.map(j=>monthly(s,j)).filter(Number.isFinite);
  const hi=Math.max(.001,...vals),lo=Math.min(0,...vals), y=v=>72-62*(v-lo)/(hi-lo);
  let body=rule(left,y(0),W-right,y(0),'#c4cedb');
  body+='<path d="'+path(indices,j=>monthly(s,j),y)+'" fill="none" stroke="'+s.color+'" stroke-width="4"/>';
  if(monthly(s,month)!=null)body+='<circle cx="'+x(month)+'" cy="'+y(monthly(s,month))+'" r="6" fill="#27334e"/>';
  return '<svg viewBox="0 0 560 84" aria-hidden="true" preserveAspectRatio="none">'+body+'</svg>';
}
function render(){
  const list=series(),active=parent<0?null:(item>=0?list[item]:roots[parent]);
  const value=active?monthly(active,month):CPI.headline[month];
  el('month').value=month;
  el('basket').textContent=parent<0?'Five parts of inflation':roots[parent].name+' breakdown';
  el('line').innerHTML=chart(false,list);el('bars').innerHTML=chart(true,list);
  el('key').innerHTML=list.map((s,i)=>'<button data-index="'+i+'" aria-pressed="'+(item===i&&parent>=0)+'"><i style="background:'+s.color+'"></i>'+s.name+'</button>').join('');
  el('tiles').innerHTML=list.map((s,i)=>s.name==='Balance'?'':'<button class="tile" data-index="'+i+'" style="--color:'+s.color+'" aria-pressed="'+(item===i&&parent>=0)+'"><b>'+s.name+'</b><strong>'+unit(monthly(s,month),'pp')+'</strong>'+spark(s)+'<small>Monthly contribution · 18 months</small></button>').join('');
  el('back').hidden=parent<0;
  el('hint').textContent=parent<0?'Select a bar segment or category to open its components.':'Select a component to inspect its contribution.';
  el('date').textContent=stamp(month);el('selected').textContent=active?active.name:'Headline CPI';
  el('number').textContent=unit(value,active?'pp':'%',active?3:2);
  const prev=active?monthly(active,month-1):CPI.headline[month-1];
  el('comparison').textContent=stamp(month-1)+' · '+unit(prev,active?'pp':'%',active?3:2);
  const total=sum(roots.map(s=>monthly(s,month)));
  el('reconcile').textContent=active?'Contribution to the monthly change in all-items CPI.':'Five-part sum '+unit(total,'pp')+'.';
  const params=new URLSearchParams({month:CPI.dates[month].slice(0,7)});
  if(parent>=0)params.set('part',roots[parent].name);
  if(item>=0)params.set('item',list[item].name);
  history.replaceState(null,'','#'+params);
}
function stop(){clearInterval(timer);timer=null;el('play').textContent='Replay months'}
document.addEventListener('click',e=>{
  const mark=e.target.closest('[data-month],[data-index]');
  if(!mark)return;
  stop();
  if(mark.hasAttribute('data-month'))month=Number(mark.dataset.month);
  if(mark.hasAttribute('data-index')){
    if(parent<0){parent=Number(mark.dataset.index);item=-1}
    else item=Number(mark.dataset.index);
  }
  render();if(e.detail===0)el('back').focus();
});
el('back').onclick=()=>{stop();parent=-1;item=-1;render();el('key').querySelector('button').focus()};
el('month').innerHTML=indices.map(j=>'<option value="'+j+'">'+stamp(j)+'</option>').join('');
el('month').onchange=e=>{stop();month=Number(e.target.value);render()};
el('play').onclick=()=>{
  if(timer){stop();return}
  if(month===end)month=start;
  render();el('play').textContent='Pause replay';
  timer=setInterval(()=>{month++;render();if(month===end)stop()},850);
};
document.addEventListener('keydown',e=>{if(e.key==='Escape'){stop();if(parent>=0)el('back').click()}});
el('vintage').textContent='Saved release '+CPI.run+'.';
render();
