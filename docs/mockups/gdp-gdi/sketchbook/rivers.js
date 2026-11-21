// Expanded spending streams use a local width scale so even smaller components are legible.
const riverViews = {fork:'Three streams', steps:'Successive joins', assets:'Asset headwaters'};
let riverView='fork';
function riverDiagram(key){
  const family=trail[1], color=family==='c'?'#517ba5':'#65a297';
  const children=accounts[key].children.filter(child=>values[child]);
  const scale=88/(Math.abs(val(key)) || 1);
  const names={residential:'Housing',nonres:'Business fixed investment',ip:'Intellectual property products'};
  const label=id=>names[id] || accounts[id].label;
  const width=id=>Math.abs(val(id))*scale;
  let art='';
  function reach(id,x,y,toX,toY,path,shade=0,annotate=true){
    const thickness=width(id);
    const bend=x+(toX-x)*.52;
    const curve=`M${x} ${y} C${bend} ${y} ${bend} ${toY} ${toX} ${toY}`;
    const fill=`color-mix(in srgb,${color} ${100-shade}%,white)`;
    const clickable=path.length>0;
    art+=`<g class="reach" ${clickable?`role="button" tabindex="0" data-river="${path.join('/')}" aria-label="Explore ${accounts[id].label}"`:''}>
      ${line(curve,fill,thickness,'transform="translate(0 4)" class="river-side"')}
      ${line(curve,fill,thickness,'class="target"')}
      ${line(curve,'white',1.5,'class="current"')}
      ${clickable?line(curve,'transparent',Math.max(24,thickness)):''}
      ${annotate?txt(x,y-thickness/2-8,label(id)+'  '+money(val(id)),'river-label','start'):''}</g>`;
  }
  const x0=24, trunkY=212, end=906;
  function trunk(start){
    reach(key,start,trunkY,end,trunkY,[],0,false);
    art+=txt(end,trunkY-width(key)/2-12,label(key)+'  '+money(val(key)),'river-total','end');
  }
  if(!children.length){
    reach(key,x0,trunkY,end,trunkY,[],0,false);
    return art+txt(x0,trunkY-width(key)/2-14,label(key)+'  '+money(val(key)),'river-total','start');
  }
  const join=680, positive=children.filter(id=>val(id)>=0);
  let bank=trunkY-positive.reduce((sum,id)=>sum+width(id),0)/2;
  function inlet(id){const y=bank+width(id)/2;bank+=width(id);return y}
  if(key==='i' && riverView==='steps'){
    // Business investment is the upstream channel. Housing joins it; inventories split off.
    const business=width('nonres'),house=width('residential'),fixed=business+house;
    reach('nonres',x0,128,365,trunkY-house/2,['nonres']);
    reach('residential',x0,325,365,trunkY+business/2,['residential'],28);
    reach('fixed',365,trunkY,680,trunkY,[],0,false);
    art+=txt(384,trunkY-fixed/2-12,'Fixed investment  '+money(val('fixed')),'river-label','start');
    trunk(680);
    reach('inventories',680,trunkY+width(key)/2,end,330,['inventories'],40,false);
    art+=txt(end,310,'Inventory change  '+money(val('inventories')),'river-label','end');
    return art;
  }
  for(const [i,id] of positive.entries()){
    const dest=inlet(id);
    const y=positive.length===1?180:75+i*(235/(positive.length-1));
    if(key==='i' && riverView==='assets' && id==='nonres'){
      const sub=['structures','equipment','ip'];
      let shelf=285-width(id)/2;
      sub.forEach((asset,j)=>{
        const destY=shelf+width(asset)/2;shelf+=width(asset);
        reach(asset,x0,166+j*91,390,destY,['nonres',asset],8+j*12);
      });
      reach(id,390,285,join,dest,[id],8);
    }else{
      reach(id,x0,y,join,dest,[id],i%3*12);
    }
  }
  trunk(join);
  for(const id of children.filter(id=>val(id)<0)){
    reach(id,join,trunkY+width(key)/2,end,350,[id],35,false);
    art+=txt(end,332,label(id)+'  '+money(val(id)),'river-label','end');
  }
  return art;
}
