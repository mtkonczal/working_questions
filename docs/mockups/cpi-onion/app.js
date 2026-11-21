const main=document.querySelector('main');
const file = key => key+'.html';
const current=studies.find(s=>file(s[0])===location.pathname.split('/').pop());
const units='Contribution to all-items CPI-U, annualized percentage points.';
const renderKey=(p,i)=>'<button data-part="'+i+'" aria-pressed="false"><span class="swatch" style="--swatch:'+p.color+'"></span>'+p.name+'</button>';
function historyChart(item) {
  const values=item.values.slice(-24),valid=values.filter(Number.isFinite);
  const hi=Math.max(0,...valid),lo=Math.min(0,...valid);
  const y=v=>86-(v-lo)*64/(hi-lo||1);
  let marks=line(54,y(0),602,y(0))+txt(45,y(0)+4,'0',13,'end');
  values.forEach((v,j)=>{
    const x=58+j*22;
    if(v==null)marks+=txt(x+8,102,'×',12,'middle');
    else marks+=rect(x,Math.min(y(v),y(0)),16,Math.max(1,Math.abs(y(v)-y(0))),v<0?minus:plus);
  });
  if(hi>0)marks+=txt(45,y(hi)+4,fmt(hi),13,'end');
  if(lo<0)marks+=txt(45,y(lo)+4,fmt(lo),13,'end');
  return svg(marks+txt(58,124,'Nov 2024',14)+txt(580,124,'Oct 2026',14,'end'),item.name+' monthly contribution in pp','0 0 610 134');
}
function detail(i) {
  const p=parts[i], change=current[0]==='change';
  const measure=c=>change?latest(c)-c.values[last-1]:latest(c);
  const children=current[0]==='rank'?[...p.children].sort((a,b)=>latest(b)-latest(a)):p.children;
  const max=Math.max(...children.map(c=>Math.abs(measure(c))),0.001);
  const remainder=measure(p)-children.reduce((sum,c)=>sum+measure(c),0);
  return '<div class="detailHead"><h2 tabindex="-1">'+p.name+'</h2><button class="close">Close</button></div><p class="summary">October contribution <strong>'+fmt(latest(p))+' pp</strong> · September '+fmt(p.values[last-1])+' pp</p><p>'+ (change?'Change from September by component (pp)':'October contribution by component (pp)')+' · open a row for its history</p>'+children.map(c=>{
    const v=measure(c),w=Math.abs(v)*50/max;
    return '<details><summary><span>'+esc(c.name)+'</span><span class="track"><b style="width:'+w+'%;left:'+(v<0?50-w:50)+'%"></b></span><span class="value">'+fmt(v)+'</span></summary><div class="history"><strong>'+esc(c.name)+'</strong><p class="note">'+units+'</p>'+historyChart(c)+'<p class="note">September '+fmt(c.values[last-1])+' pp · October '+fmt(v)+' pp · × indicates unavailable effects.</p></div></details>';
  }).join('')+'<p class="note">Balance after displayed components '+fmt(Math.abs(remainder)<1e-9?0:remainder)+' pp. This balance includes omitted items, rounding and independent seasonal adjustment.</p>';
}
if(!current){
  main.innerHTML='<h1>Inside CPI inflation</h1><p class="deck">Explore the October 2026 release in the <a href="wall.html">interactive CPI wall</a>, or browse the ten original studies.</p><div class="gallery">'+studies.map(([k,title,desc])=>'<a href="'+file(k)+'" class="'+k+'"><div class="preview" aria-hidden="true">'+draw(k)+'</div><h2>'+title+' ↗</h2><p>'+desc+'</p></a>').join('')+'</div>';
}else{
  const [k,title,desc]=current,n=studies.indexOf(current);
  document.body.className=k;
  main.innerHTML='<h1>'+title+'</h1><p class="deck">'+(k==='change'?'October minus September contribution to all-items CPI-U, annualized percentage points.':units)+'</p><div class="stage"><div class="plot '+(!['wheel','onion'].includes(k)?'wide':'')+'">'+draw(k)+'</div><div class="keys" aria-label="Choose a CPI component">'+parts.map(renderKey).join('')+'</div><p class="guide">'+(['onion','wheel'].includes(k)?'Each color represents one category. ':'')+'Select a color or category name for its breakdown.</p><section class="detail" hidden></section></div><footer>BLS, CPI-U, seasonally adjusted. Published effects unavailable for shutdown months. Mike Konczal.<details><summary>Measure and vintage</summary><p>Monthly published effects multiplied by 12. Independent seasonal adjustment can leave a difference between the five-part sum and headline inflation. October 2026 release, '+CPI.run+'.</p></details><nav class="pages"><a href="'+file(studies[(n+9)%10][0])+'">← '+studies[(n+9)%10][1]+'</a><a href="'+file(studies[(n+1)%10][0])+'">'+studies[(n+1)%10][1]+' →</a></nav></footer>';
  const panel=main.querySelector('.detail'),buttons=[...main.querySelectorAll('.keys button')];
  const slugs=['food','energy','core-goods','shelter','other-core-services'];
  let previous=-1;
  function sync(focus){
    const i=slugs.indexOf(location.hash.slice(1));
    buttons.forEach((b,j)=>b.setAttribute('aria-pressed',String(i===j)));
    panel.hidden=i<0;
    if(i>=0){
      panel.style.setProperty('--accent',parts[i].color); panel.innerHTML=detail(i);
      if(focus)panel.querySelector('h2').focus();
    }else if(focus&&previous>=0)buttons[previous].focus();
    previous=i;
  }
  main.addEventListener('click',e=>{
    const hit=e.target.closest('[data-part]');
    if(hit){const hash='#'+slugs[Number(hit.dataset.part)];if(location.hash===hash)sync(true);else location.hash=hash}
    if(e.target.closest('.close'))location.hash='';
  });
  window.addEventListener('hashchange',()=>sync(true));
  window.addEventListener('keydown',e=>{if(e.key==='Escape'&&location.hash)location.hash=''});
  sync(Boolean(location.hash));
}
