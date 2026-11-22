const groups = ['All people','Under 18','Ages 18–64','Ages 65+'];
const populations = ['people of all ages','children under 18','adults ages 18–64','adults ages 65 and over'];
const official = [11.1,15.3,10.0,9.7];
const officialPlus = [11.1,15.2,10.0,9.7];
const supplemental = [12.9,13.7,12.2,14.2];
const benefits = [
  ['Social Security',[8.31,1.87,3.35,32.99]],
  ['Refundable tax credits',[1.92,4.70,1.45,0.11]],
  ['SNAP',[1.03,1.85,0.77,0.91]],
  ['Housing subsidies',[0.83,1.22,0.58,1.19]]
];
const census = 'https://www2.census.gov/library/publications/2024/demo/p60-283.pdf';
const studies = [
  ['crossings','Who clears the line?','Annual benefit Sankey','Start with everyone below the supplemental poverty line when one benefit is left out. Count it and follow the split.','#cddfe9','#15334a','#a04020'],
  ['portrait','Out of every hundred','Population portrait','How many people live below the official poverty line?','#f2dca1','#253a32','#973d21'],
  ['composition','Who makes up the total?','Age composition','Compare the age mix of the population with the age mix of people in official poverty.','#dae2c3','#243a30','#41644c'],
  ['depth','How far from the line?','Resources relative to need','Place people along a scale of annual resources relative to their own supplemental poverty threshold.','#e5d9ea','#3a2a49','#694883'],
  ['account','What benefits buy','Policy account','How much higher would measured poverty be if one benefit were left out?','#e5c8b6','#432a2e','#873e35'],
  ['measures','Two poverty measures','Paired estimates','See how the choice of resources and threshold changes the rate for each age group.','#f1d8ce','#432e32','#a14439']
];
// Table B-7, weighted people in thousands. Each comparison restores one nonnegative benefit.
const belowWithBenefits = [42840,9962,24500,8384];
const crossings = [[27620,1364,6717,19540],[6388,3420,2905,63],[3427,1346,1540,542],[2758,885,1171,702]];
const million = n => (n/1000).toFixed(1)+'m';
const personCount = n => n<1000 ? (n*1000).toLocaleString('en-US') : (n/1000).toFixed(1)+' million';
const paper = 'var(--paper)', ink = 'var(--ink)', accent = 'var(--accent)';
const muted = '#a7b4ac';
const rect = (x,y,w,h,color) => '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+color+'"/>';
const label = (x,y,str,size=16,anchor='start',bold=false) => '<text x="'+x+'" y="'+y+'" text-anchor="'+anchor+'" font-size="'+size+'" class="'+(bold?'figure':'')+'">'+str+'</text>';
const line = (x,y,X,Y,color=ink,dash='') => '<line x1="'+x+'" y1="'+y+'" x2="'+X+'" y2="'+Y+'" stroke="'+color+'" stroke-width="2" stroke-dasharray="'+dash+'"/>';
function portrait(g){
  const n = Math.round(official[g]);
  let drawing = label(8,63,official[g].toFixed(1)+'%',70,'start',true)+label(227,54,'below the line',21);
  for(let i=0;i<100;i++){
    const x=10+(i%20)*23, y=79+Math.floor(i/20)*30;
    drawing+='<g transform="translate('+x+' '+y+')" fill="'+(i<n?accent:muted)+'"><circle cx="8" cy="3" r="3.2"/><path d="M5 7h6l4 8-2.6 1-2.1-4.2V25H7.7v-8H7v8H4.6V11.8L2.5 16 0 15z"/></g>';
  }
  return [drawing,official[g].toFixed(1)+'% of '+populations[g]+' were below the official poverty threshold in 2023.','Each figure represents one percentage point. The symbols round to the nearest whole point.'];
}
function flows(g, benefit=0, counted=true){
  const name=benefits[benefit][0];
  const lifted=crossings[benefit][g], remaining=belowWithBenefits[g];
  const total=lifted+remaining, upper=94*lifted/total;
  function ribbon(y, end, height, color){
    return '<path fill="'+color+'" d="M8 '+y+' H68 C168 '+y+' 177 '+end+' 277 '+end+' H303 v'+height+' H277 C177 '+(end+height)+' 168 '+(y+height)+' 68 '+(y+height)+' H8 Z"/>';
  }
  let art=label(8,22,name,23,'start',true)+label(8,53,million(total)+' below if omitted',19);
  if(counted){
    art+=ribbon(92,68,upper,accent)+ribbon(92+upper,133+upper,94-upper,muted);
    art+=label(312,76+upper/2,million(lifted),25,'start',true)+label(312,96+upper/2,'at or above',17);
    art+=label(312,142+upper+(94-upper)/2,million(remaining),25,'start',true)+label(312,162+upper+(94-upper)/2,'still below',17);
  }else{
    art+=ribbon(92,92,94,muted)+label(312,140,million(total),25,'start',true)+label(312,163,'below',17);
  }
  const detail=counted ? 'Counting '+name+' brings '+personCount(lifted)+' people in this group up to or above their 2023 threshold. '+personCount(remaining)+' remain below.' : 'With '+name+' omitted, '+personCount(total)+' people in this group fall below their 2023 threshold.';
  return [art,detail,'Ribbon widths divide the group below the line with this benefit omitted. Both sides use the same people, thresholds and year. Other income, expenses and behavior are held fixed.'];
}
function account(g){
  const top=Math.ceil(Math.max(...benefits.map(([,v])=>v[g]))/2)*2;
  let drawing=label(5,26,'Increase in the SPM rate if omitted',21);
  benefits.forEach(([name,v],i)=>{
    const y=58+i*52;
    drawing+=label(5,y,name,18)+label(458,y,'+'+v[g].toFixed(2)+' pp',19,'end',true)+rect(5,y+6,445*v[g]/top,14,i===0?accent:ink);
  });
  return [drawing,'Leaving Social Security out of resources raises the calculated SPM rate for '+populations[g]+' by '+benefits[0][1][g].toFixed(2)+' percentage points.','Census removes one resource at a time and holds everything else fixed. The effects overlap. Adding the bars would double-count some people.'];
}
function composition(g){
  // Table A-3, weighted people in thousands in the official poverty universe.
  const all=[331800,72220,200400,59240], poor=[36790,11020,20000,5768];
  const colors=['','#435e50','#879d68','#d6aa65'];
  let art='';
  for(const [j,data] of [all,poor].entries()){
    const y=30+j*88;
    art+=label(6,y,j?'People in poverty':'Population',20,'start',true);
    let x=6;
    for(let i=1;i<4;i++){
      const share=data[i]/data[0],w=454*share;
      art+=rect(x,y+9,w-1,30,g&&i!==g?'#b7c1ad':colors[i])+label(x+w/2,y+60,Math.round(share*100)+'%',17,'middle');
      x+=w;
    }
  }
  [1,2,3].forEach((i,j)=>{art+=rect(5+j*154,211,13,13,colors[i])+label(23+j*154,224,groups[i],17)});
  const age=g||1;
  return [art,'In 2023, '+populations[age]+' made up '+(100*all[age]/all[0]).toFixed(1)+'% of the population and '+(100*poor[age]/poor[0]).toFixed(1)+'% of people in official poverty.','Each strip sums to about 100%. The denominator changes from everyone in the official poverty universe in the top strip to everyone below the line in the bottom strip.'];
}
function depth(g){
  // Table B-5, SPM shares within age groups. Bins and percentages are published values.
  const shares=[[4.4,8.5,14.8,13.6,36.3,22.5],[3.6,10.1,19.1,16.3,35,16],[4.4,7.9,13.2,12.9,37.4,24.2],[5.3,8.8,14.7,12.7,33.9,24.5]][g];
  const bands=['<½','½–<1','1–<1½','1½–<2','2–<4','4+'];
  let art=label(7,22,'Share of people in each band',19);
  shares.forEach((v,i)=>{
    const x=12+i*76,h=v*3.4;
    art+=rect(x,187-h,57,h,i<2?accent:muted)+label(x+28,179-h,v.toFixed(1)+'%',17,'middle')+label(x+28,211,bands[i].replaceAll('<','&lt;'),16,'middle');
  });
  art+=line(155,52,155,190,ink,'4 4')+label(162,52,'Poverty line',15)+label(235,241,'Annual resources ÷ family unit’s threshold',17,'middle');
  return [art,shares[0].toFixed(1)+'% of '+populations[g]+' had resources below half their threshold. Another '+shares[1].toFixed(1)+'% had at least half but fell short of the line.','Each bar gives the share in one resource band. A ratio of 1 means resources exactly cover the threshold. A ratio of 2 means they are twice the threshold.'];
}
function measures(g){
  let drawing=label(168,23,'◆ Official+',17)+label(324,23,'● SPM',17);
  const selected=g?[g]:[0,1,2,3],x=v=>128+(v-8)*39;
  selected.forEach((i,j)=>{
    const y=62+j*48;
    const a=x(officialPlus[i]),b=x(supplemental[i]);
    drawing+=label(4,y+5,groups[i],17)+line(a,y,b,y)+
      '<path d="M'+a+' '+(y-7)+'l7 7 -7 7 -7 -7z" fill="'+ink+'"/><circle cx="'+b+'" cy="'+y+'" r="7" fill="'+accent+'"/>'+
      label(a,y-12,officialPlus[i].toFixed(1)+'%',14,'middle')+label(b,y+22,supplemental[i].toFixed(1)+'%',14,'middle');
  });
  return [drawing,'In 2023, '+populations[g]+' had a rate of '+officialPlus[g].toFixed(1)+'% under Official+ and '+supplemental[g].toFixed(1)+'% under the SPM.','Official+ extends the official universe to include unrelated children under 15, giving both measures the same population. Differences in the rates alone cannot tell us which individuals changed classification.'];
}
const drawers=[flows,portrait,composition,depth,account,measures];
const sources=['Table B-7','Figure 2','Table A-3','Table B-5','Table B-6','Figure 7 and table B-4'];
const pages=[56,9,28,53,55,16];
const stamp='United States · 2023';
const style = s=>'--paper:'+s[4]+';--ink:'+s[5]+';--accent:'+s[6];
function svg(i,g,benefit=0,counted=true){
  const [art,desc]=drawers[i](g,benefit,counted);
  return '<svg class="art" viewBox="0 0 470 250" role="img" aria-label="'+desc+'">'+art+'</svg>';
}
const main=document.querySelector('main');
const route = slug => "#"+slug;
function render(){
  const [slug,age,program,state]=location.hash.slice(1).split('/');
  const i=studies.findIndex(s=>s[0]===slug);
  if(i===-1){
    document.title='Poverty | Working Questions';
    main.innerHTML='<div class="intro"><h1>Poverty</h1><p>Who was poor in 2023, and which benefits brought families above the line?</p></div><div class="gallery">'+studies.map((s,j)=>'<a class="plate" style="'+style(s)+'" href="'+route(s[0])+'"><h2>'+s[1]+'</h2><p class="tag">'+stamp+'</p>'+svg(j,0)+'<div class="foot">'+s[2]+'<b aria-hidden="true">↗</b></div></a>').join('')+'</div>';
    return;
  }
  const g=[1,2,3].includes(Number(age))?Number(age):0;
  const benefit=[1,2,3].includes(Number(program))?Number(program):0;
  const isFlow=slug==='crossings';
  const counted=state==='count';
  const s=studies[i],[,desc,note]=drawers[i](g,benefit,counted);
  const options=(names,selected)=>names.map((name,k)=>'<option value="'+k+'" '+(selected===k?'selected':'')+'>'+name+'</option>').join('');
  const extra=isFlow ? '<label for="program">Benefit</label><select id="program">'+options(benefits.map(b=>b[0]),benefit)+'</select><button id="count">'+(counted?'Leave benefit out':'Count benefit')+'</button>' : '';
  document.title=s[1]+' | Poverty';
  main.innerHTML='<a class="back" href="#gallery">← All six views</a><article class="detail" style="'+style(s)+'"><h1>'+s[1]+'</h1><p class="deck">'+s[3]+'</p><div class="controls"><label for="age">Population</label><select id="age">'+options(groups,g)+'</select>'+extra+'</div><div class="work">'+svg(i,g,benefit,counted)+'<div><p class="readout">'+desc+'</p><p class="note">'+note+'</p></div></div><p class="sources">'+stamp+' · <a href="'+census+'#page='+pages[i]+'">Census '+sources[i]+'</a></p></article>';
  function update(focus,include){
    const age=document.querySelector('#age').value;
    const program=document.querySelector('#program')?.value;
    const suffix=isFlow?'/'+program+'/'+(include?'count':'omit'):'';
    history.replaceState(null,'','#'+slug+'/'+age+suffix);
    render();
    document.getElementById(focus).focus();
  }
  document.querySelector('#age').onchange=()=>update('age',counted);
  if(isFlow){
    document.querySelector('#program').onchange=()=>update('program',counted);
    document.querySelector('#count').onclick=()=>update('count',!counted);
  }
}

window.addEventListener('hashchange',()=>{render();main.focus();scrollTo(0,0)});
render();
