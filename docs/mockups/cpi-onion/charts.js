const parts = CPI.parts, last = CPI.dates.length - 1;
const latest = p => p.values[last];
const fmt = n => n == null ? 'n/a' : (n > 0 ? '+' : '') + n.toFixed(2).replace('-', '−');
const short = ['Food','Energy','Core goods','Shelter','Other core services'];
const ink = '#202c36', grid = '#bac5ca', minus = '#a84645', plus = '#22746b';
const esc = s => String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
const rect = (x,y,w,h,fill) => '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+fill+'"/>';
const line = (x,y,X,Y,color=grid) => '<line x1="'+x+'" y1="'+y+'" x2="'+X+'" y2="'+Y+'" stroke="'+color+'"/>';
const txt = (x,y,s,size=17,anchor='start',fill=ink) => '<text x="'+x+'" y="'+y+'" fill="'+fill+'" text-anchor="'+anchor+'" font-size="'+size+'">'+esc(s)+'</text>';
function target(i, shapes) {
  return '<g data-part="'+i+'"><title>'+parts[i].name+' · '+fmt(latest(parts[i]))+' pp in October</title>'+shapes+'</g>';
}
function svg(body, label, box='0 0 680 320') {
  return '<svg viewBox="'+box+'" aria-label="'+esc(label)+'" role="img">'+body+'</svg>';
}
function rows(fn, order=parts.map((_,i)=>i)) {
  return order.map((i,j)=>target(i,rect(8,30+j*52,664,50,'transparent')+fn(parts[i],i,56+j*52))).join('');
}
function draw(key) {
  let body='';
  if (key==='onion') {
    // Each arch is an equal-width navigation target. The labels give the magnitudes.
    parts.forEach((p,i)=>{
      const r=242-i*43, inner=r-40, x=340, y=277;
      const arc='M '+(x-r)+' '+y+' a '+r+' '+r+' 0 0 1 '+2*r+' 0 h -40 a '+inner+' '+inner+' 0 0 0 '+(-2*inner)+' 0 Z';
      body+=target(i,'<path d="'+arc+'" fill="'+p.color+'"/>'+txt(x,y-r+26,(i===4?'':short[i]+'   ')+fmt(latest(p)),18,'middle',i===2?'white':ink));
    });
  } else if(key==='facets'){
    const window=24, all=parts.flatMap(p=>p.values.slice(-window)).filter(Number.isFinite);
    const hi=Math.ceil(Math.max(...all)),lo=Math.floor(Math.min(...all));
    const y=v=>228-(v-lo)*178/(hi-lo);
    parts.forEach((p,i)=>{
      const x=24+130*i;
      let s=rect(x,12,126,295,'transparent')+txt(x,33,short[i],i===4?13:16)+line(x,y(0),x+117,y(0));
      p.values.slice(-window).forEach((v,j)=>{if(v!=null)s+=rect(x+j*4.9,Math.min(y(v),y(0)),4,Math.max(1,Math.abs(y(v)-y(0))),p.color)});
      body+=target(i,s+txt(x,262,fmt(latest(p)),24)+txt(x,287,'Oct 2026',14));
    });
    body+=txt(24,315,'Nov 2024–Oct 2026 · common scale '+lo+' to +'+hi+' pp',14);
  } else if(key==='bridge'){
    let sum=0; const y=v=>257-v*43;
    parts.forEach((p,i)=>{
      const n=latest(p),x=26+i*131;
      body+=target(i,rect(x,Math.min(y(sum+n),y(sum)),101,Math.abs(n)*43,p.color)+txt(x+50,y(sum+n)-10,fmt(n),18,'middle')+txt(x+50,284,short[i],i===4?13:16,'middle'));
      sum+=n;if(i<4)body+=line(x+101,y(sum),x+131,y(sum));
    });
    body+=line(18,257,666,257)+txt(655,30,'Five-part sum  '+fmt(sum)+' pp',17,'end');
  } else if(key==='calendar'){
    const months=CPI.dates.slice(-12).map(d=>new Date(d+'T12:00:00Z').toLocaleString('en-US',{month:'short',timeZone:'UTC'}));
    months.forEach((m,j)=>body+=txt(169+j*43,24,m,13,'middle'));
    body+=rows((p,i,y)=>txt(8,y+5,short[i],15)+p.values.slice(-12).map((v,j)=>{
      const color=v==null?'#e1e5e5':v<0?minus:plus, x=150+j*43;
      return rect(x,y-16,39,32,color)+txt(x+19.5,y+5,v==null?'·':v.toFixed(1).replace('-','−'),14,'middle',v==null?ink:'white');
    }).join(''));
  } else if(key==='baseline'){
    const x=v=>221+v*255;
    body+=txt(211,20,'○  2017–19 mean',15)+txt(418,20,'●  October',15);
    body+=rows((p,i,y)=>{
      const a=x(p.baseline),b=x(latest(p));
      return txt(16,y+6,short[i])+line(a,y,b,y,ink)+'<circle cx="'+a+'" cy="'+y+'" r="8" fill="white" stroke="'+ink+'"/><circle cx="'+b+'" cy="'+y+'" r="10" fill="'+p.color+'" stroke="'+ink+'"/>'+txt(658,y+6,fmt(latest(p)-p.baseline)+' pp',17,'end');
    });
    body+=txt(658,306,'Right column shows the difference from the mean',15,'end');
  } else if(key==='stack'){
    const vals=CPI.dates.slice(-12).map((_,j)=>parts.map(p=>p.values[last-11+j]));
    const pos=v=>v.reduce((a,n)=>a+Math.max(0,n),0), neg=v=>v.reduce((a,n)=>a+Math.min(0,n),0);
    const hi=Math.ceil(Math.max(...vals.map(pos))),lo=Math.floor(Math.min(...vals.map(neg))),y=v=>255-(v-lo)*211/(hi-lo);
    [lo,0,hi].forEach(v=>body+=line(40,y(v),666,y(v))+txt(31,y(v)+5,v,14,'end'));
    vals.forEach((v,j)=>{
      let up=0,down=0;const x=49+j*51;
      if(v.every(Number.isFinite))v.forEach((n,i)=>{
        const base=n>=0?up:down;body+=target(i,rect(x,Math.min(y(base+n),y(base)),38,Math.abs(y(base+n)-y(base)),parts[i].color));
        if(n>=0)up+=n;else down+=n;
      });else body+=txt(x+18,120,'n/a',13,'middle');
      body+=txt(x+19,285,new Date(CPI.dates[last-11+j]+'T12:00:00Z').toLocaleString('en-US',{month:'short',timeZone:'UTC'}),15,'middle');
    });
  } else if(key==='ledger'){
    ['August','September','October'].forEach((s,j)=>body+=txt(336+j*147,25,s,17,'end'));
    body+=rows((p,i,y)=>rect(16,y-12,9,22,p.color)+txt(37,y+6,short[i])+p.values.slice(-3).map((v,j)=>txt(336+j*147,y+6,fmt(v),22,'end')).join(''));
  } else if(key==='wheel'){
    parts.forEach((p,i)=>{
      const a=-Math.PI/2+i*2*Math.PI/5,b=a+2*Math.PI/5, mid=(a+b)/2;
      const pt=(r,t)=>[340+r*Math.cos(t),158+r*Math.sin(t)].join(' ');
      const path='M '+pt(147,a)+' A 147 147 0 0 1 '+pt(147,b)+' L '+pt(65,b)+' A 65 65 0 0 0 '+pt(65,a)+' Z';
      body+=target(i,'<path fill="'+p.color+'" stroke="white" stroke-width="3" d="'+path+'"/>'+txt(340+110*Math.cos(mid),163+110*Math.sin(mid),fmt(latest(p)),18,'middle',i===2?'white':ink));
    });body+=txt(340,155,'CPI-U',22,'middle')+txt(340,178,'October',15,'middle');
  } else if(key==='change'){
    const x=545,scale=94;
    body+=line(x,30,x,294);
    body+=rows((p,i,y)=>{
      const d=latest(p)-p.values[last-1];return txt(10,y+6,short[i],16)+rect(Math.min(x,x+d*scale),y-10,Math.abs(d)*scale,20,p.color)+txt(665,y+6,fmt(d),18,'end');
    });
  } else {
    const order=parts.map((_,i)=>i).sort((a,b)=>latest(parts[b])-latest(parts[a]));
    body=rows((p,i,y)=>txt(10,y+6,short[i])+rect(190,y-13,latest(p)*290,26,p.color)+txt(656,y+6,fmt(latest(p)),20,'end'),order);
  }
  return svg(body,studies.find(s=>s[0]===key)[1]);
}
