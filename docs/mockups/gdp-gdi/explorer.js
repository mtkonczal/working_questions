const period="2026Q2", prior="2026Q1", wall=document.querySelector("#wall"), menu=document.querySelector("#study");
const quiet=matchMedia("(prefers-reduced-motion:reduce)");
let paused=quiet.matches;
let economyView="markets";
const formatLevel=v=>(v<0?"−":"")+"$"+(Math.abs(v)>=1e6?(Math.abs(v)/1e6).toFixed(2)+"T":(Math.abs(v)/1e3).toFixed(1)+"B");
const tint={gdi:"teal",pay:"teal",surplus:"teal",wages:"teal",supplements:"teal",gap:"orange",nx:"orange",imports:"orange",currentbalance:"orange",taxes:"orange",cfc:"gold",g:"gold",saving:"gold"};
const data={...series};
data.taxes={table:"T11000",line:"7 − 8",code:"Production taxes less subsidies",values:Object.fromEntries(Object.entries(data.tax.values).map(([q,v])=>[q,v-data.subsidy.values[q]]))};
menu.innerHTML=studies.map((s,i)=>'<option value="'+s.id+'">'+(i+1)+'. '+s.title+'</option>').join("");
menu.onchange=()=>location.hash=menu.value;
function state(){
 const [id,...trail]=location.hash.slice(1).split("/");
 return {s:studies.find(i=>i.id===id)||studies[0],trail:trail.filter(k=>Object.hasOwn(accounts,k)).slice(-14)};
}
function lineChart(key,large=false){
 const values=data[key].values,qs=Object.keys(values).sort(),v=qs.map(q=>values[q]),w=300,h=large?116:66;
 const lo=Math.min(...v),hi=Math.max(...v),range=hi-lo||1;
 const y=x=>h-7-(x-lo)/range*(h-14),x=i=>6+(w-12)*i/(v.length-1);
 const pts=v.map((n,i)=>[x(i).toFixed(1),y(n).toFixed(1)].join(","));
 const zero=lo<0&&hi>0?'<line x1="0" x2="300" y1="'+y(0)+'" y2="'+y(0)+'" stroke="#a8b0bc" stroke-dasharray="3 3"/>':'';
 return '<svg role="img" aria-label="'+accounts[key].label+', '+qs[0]+' through '+qs.at(-1)+', from '+formatLevel(v[0])+' to '+formatLevel(v.at(-1))+'" class="trend" viewBox="0 0 '+w+' '+h+'" preserveAspectRatio="none">'+zero+'<path d="M'+pts.join(" L")+' L294,'+h+' L6,'+h+' Z" fill="currentColor" opacity=".08"/><polyline points="'+pts.join(" ")+'" fill="none" stroke="currentColor" stroke-width="2.6" vector-effect="non-scaling-stroke"/><circle cx="294" cy="'+y(v.at(-1))+'" r="3" fill="currentColor"/></svg><div class="axis"><span>2019 Q1</span><span>2026 Q2</span></div>';
}
function source(k){
 const d=data[k];if(!d)return "";
 const digits=d.table.slice(1),table=Number(digits[0])+"."+Number(digits.slice(1,3))+(digits.slice(3)!=="00"?"."+Number(digits.slice(3)):"");
 return "NIPA table "+table+", line "+d.line;
}
function card(k,href,slot,next){
 const a=accounts[k],d=data[k],latest=d?.values[period],change=d?latest-d.values[prior]:0;
 return '<a class="tile '+(tint[k]||"blue")+'" style="--slot:t'+slot+';--delay:'+slot*24+'ms" href="'+href+'" data-card="'+k+'"><div class="tile-head"><h2>'+a.label+'</h2><span class="expand" aria-hidden="true">↗</span></div>'+(d?'<strong class="value">'+formatLevel(latest)+'</strong><div class="delta">'+(change>0?"+":"")+formatLevel(change)+' from Q1</div>'+lineChart(k):'<p>'+a.description+'</p>')+'<div class="tile-foot">'+(next?'Explore '+a.children.length+' branches':'Inspect series')+'</div></a>';
}
function breakdown(keys,pathTo){
 const observed=keys.filter(k=>data[k]);
 const max=Math.max(...observed.map(k=>Math.abs(data[k].values[period])),1);
 return '<div class="breakdown"><p>Selected account lines · 2026 Q2</p>'+observed.map(k=>{
 const value=data[k].values[period];
 return '<a href="'+pathTo(k)+'"><span>'+accounts[k].label+'</span><strong>'+formatLevel(value)+'</strong><i style="width:'+Math.max(1,Math.abs(value)/max*100)+'%"></i></a>';
 }).join("")+'</div>';
}
function table(k){
 const qs=Object.keys(data[k].values).sort().slice(-4).reverse();
 return '<table><caption>Recent quarters · billions of dollars, SAAR</caption><tbody>'+qs.map(q=>'<tr><th>'+q.replace("Q"," Q")+'</th><td>'+(data[k].values[q]/1000).toLocaleString("en-US",{minimumFractionDigits:1,maximumFractionDigits:1})+'</td></tr>').join("")+'</tbody></table>';
}
function render(){
 const {s,trail}=state(),k=trail.at(-1),a=accounts[k],children=a?.children||[],link=p=>"#"+[s.id,...p].join("/"),parent=accounts[trail.at(-2)];
 const childKeys=k?children:s.tiles;
 const keys=[...new Set([...childKeys,...(k?(parent?.children||[]):[]),...s.tiles,"gdp","gdi"])].filter(i=>i!==k).slice(0,8);
 const leaf=!!k&&!children.length&&data[k];
 menu.value=s.id;document.title=(a?.label||s.title)+" | Working Questions";
 const crumb='<nav class="crumb" aria-label="Selection"><a href="#'+s.id+'">'+s.title+'</a>'+trail.map((id,i)=>' <span>›</span> <a href="'+link(trail.slice(0,i+1))+'">'+accounts[id].label+'</a>').join("")+'</nav>';
 const selectedPlan=children.length>=1&&children.length<=4?{title:a.label,type:"branches",nodes:[k,...children]}:null;
 const pathTo=id=>k===id?link(trail):link([...trail,id]);
 const extended=s.id==="loop"&&!k&&economyView==="sectors";
 const matrix=k&&children.length>4&&children.every(id=>data[id]);
 const body=leaf?'<div class="series-view"><strong>'+formatLevel(data[k].values[period])+'</strong>'+lineChart(k,true)+table(k)+'</div>':matrix?breakdown(children,pathTo):extended?sectorScene():scene(selectedPlan||s);
 const expl=k?(a.description||source(k)):s.subtitle;
 const strip=k&&children.length&&!matrix?'<nav class="branches" aria-label="Explore branches">'+children.map(id=>'<a href="'+pathTo(id)+'">'+accounts[id].label+'</a>').join("")+'</nav>':'';
 const viewSwitch=s.id==="loop"&&!k?'<div class="view-switch" aria-label="Circular flow view"><button data-view="markets" aria-pressed="'+!extended+'">Two markets</button><button data-view="sectors" aria-pressed="'+extended+'">Extended economy</button></div>':'';
 const unitNote=matrix?"Bar lengths compare the absolute values of these account lines.":extended?"Selected sector transactions. Click a route for its national account.":leaf?source(k)+' · '+data[k].code:(s.type==="circuit"&&!selectedPlan?'Blue carries payments. Green carries goods, services and labor.':'Lines trace accounting relationships. Widths are schematic.');
 wall.innerHTML='<section class="stage">'+(k?crumb:'<div class="date"><i></i> 2026 Q2 <span> United States</span></div>')+'<h1 tabindex="-1">'+(a?.label||s.title)+'</h1><p class="dek">'+(expl||(data[k]?source(k):""))+'</p>'+viewSwitch+body+strip+'<div class="tools"><p>'+unitNote+'</p>'+(k?'<a class="control" href="'+link(trail.slice(0,-1))+'">Back</a>':'')+(!leaf&&!matrix?'<button id="pause" type="button">'+(paused?'Play':'Pause')+' flow</button>':'')+'</div></section>'+keys.map((id,i)=>card(id,pathTo(id),i,accounts[id].children.length)).join("");
 wall.classList.toggle("paused",paused);
 wall.querySelectorAll("[data-view]").forEach(button=>{button.onclick=()=>{
   economyView=button.dataset.view;render();wall.querySelector('[data-view="'+economyView+'"]').focus({preventScroll:true});
 };});
 const pause=wall.querySelector("#pause");
 if(pause)pause.onclick=()=>{paused=!paused;wall.classList.toggle("paused",paused);pause.textContent=(paused?"Play":"Pause")+" flow";};
 wall.querySelectorAll("[data-key]").forEach(el=>{
  const go=()=>{location.hash=pathTo(el.dataset.key);};
  el.onclick=go;el.onkeydown=e=>{if(e.key==="Enter"||e.key===" "){e.preventDefault();go();}};
 });
}
window.addEventListener("keydown",e=>{if(e.key==="Escape"){const {s,trail}=state();if(trail.length)location.hash=[s.id,...trail.slice(0,-1)].join("/");}});
window.addEventListener("hashchange",()=>{render();wall.querySelector("h1").focus({preventScroll:true});window.scrollTo(0,0);});
render();
