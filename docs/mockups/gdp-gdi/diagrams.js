// Each study identifies a macroeconomic relationship, a diagram topology, and the
// series initially pinned to its wall. Centers and pipes remain usable at any depth.
const studies=[
 ["loop","The circular economy","Households and firms exchange products and labor through two markets.","circuit","households products business factors","gdp gdi c pay i g nx gap"],
 ["books","Two measures of output","Follow the expenditure and income estimates of domestic production.","balance","gdp output gdi","gdp gdi gap c pay surplus taxes cfc"],
 ["ribbon","Final expenditure","Trace the four components of final expenditure.","branches","gdp c i g nx","c i g nx goods services exports imports"],
 ["sectors","Personal income and outlays","Trace income into taxes, outlays and saving.","chain","personal ptax disposable outlays saving","personal disposable outlays saving ptax transfers c assetincome"],
 ["circuit","Government accounts","Trace receipts and spending into net government saving.","balance","receipts govsaving currentgov","receipts currentgov govsaving g govcons govpayments govinterest subsidy"],
 ["dial","Income from production","Open the four components of gross domestic income.","branches","gdi pay surplus taxes cfc","pay surplus taxes cfc wages supplements private public"],
 ["tree","Capital formation","Separate fixed assets from the change in inventories.","tree","i fixed inventories nonres residential","i fixed inventories residential nonres structures equipment ip"],
 ["stairs","The corporate account","Follow domestic profits through taxes and distributions.","tree","profit aftertax corptax dividends retained","profit corptax aftertax dividends retained surplus private cfc"],
 ["border","The open economy","Follow current receipts and payments across the U.S. border.","balance","worldreceipts currentbalance worldpayments","exports imports incin incout transferin transferout currentbalance nx"],
 ["gap","Saving and investment","Connect gross saving, investment and the external financing balance.","branches","capital grosssaving totalinvestment capitaltransfers netlending","grosssaving totalinvestment netlending capitaltransfers netsaving cfc govinvestment gap"],
 ["purchase","Household consumption","Follow household demand through goods and services.","tree","c goods services durable nondurable","c goods services durable nondurable housing health food"],
 ["bridge","The pay packet","Separate wages from employer contributions for benefits and social insurance.","tree","pay supplements wages benefits insurance","pay wages supplements benefits insurance payresident payforeign gdi"]
].map(([id,title,subtitle,type,nodes,tiles])=>({id,title,subtitle,type,nodes:nodes.split(" "),tiles:tiles.split(" ")}));
const palette={blue:["#3759cd","#a9c1ff","#4562b6","#263b80"],teal:["#16847c","#a5dfcd","#438e83","#28605e"],orange:["#ba542e","#ffbb94","#d67c57","#98492e"],gold:["#94691b","#f3d99b","#c8a355","#896b32"]};
const lightInk="#29364d";
function element(key,body,cls) {
 return '<g tabindex="0" role="button" data-key="'+key+'" aria-label="Explore '+accounts[key].label+'" class="'+cls+'"><title>'+accounts[key].label+'</title>'+body+'</g>';
}
function poly(points,fill,stroke="#33435a"){return '<polygon points="'+points+'" fill="'+fill+'" stroke="'+stroke+'" stroke-width="1.2" stroke-linejoin="round"/>';}
function block(x,y,w,d,h,colors){
 const a=[x,y],b=[x+w,y-w*.42],c=[x+w-d,y-(w+d)*.42],e=[x-d,y-d*.42];
 const top=p=>[p[0],p[1]-h];
 return poly([a,b,top(b),top(a)].join(" "),colors[2])+poly([a,e,top(e),top(a)].join(" "),colors[3])+poly([top(a),top(b),top(c),top(e)].join(" "),colors[1]);
}
function station(key,pos,color,type,label){
 const [x,y]=pos,p=palette[color];
 let art=block(0,12,43,43,6,["","#f6f7fa","#b4bfd0","#94a2b8"]);
 if(type==="homes"){
  for(const [a,b] of [[-13,-7],[11,2]]){art+=block(a,b,17,15,17,p)+poly([[a-16,b-23],[a-8,b-34],[a+1,b-17]].join(" "),p[3])+poly([[a-8,b-34],[a+9,b-41],[a+18,b-24],[a+1,b-17]].join(" "),p[1]);}
 }else if(type==="works"){
  art+=block(0,2,30,28,21,p)+block(15,-26,6,6,23,p)+block(1,-25,6,6,14,p);
 }else if(type==="market"){
  art+=block(0,1,29,25,9,p);for(const [a,b] of [[0,-9],[23,-19],[-19,-18]])art+=block(a,b,3,3,15,p);
  art+=block(0,-24,32,27,5,p);
 }else if(type==="bank"){
  art+=block(0,0,26,24,7,p);for(let j=0;j<3;j++)art+=block(j*9,-8-j*4,4,4,17,p);
  art+=block(0,-25,27,24,5,p);
 }else{art+=block(0,0,29,27,18,p)+block(0,-20,21,20,8,p);}
 const text=label||accounts[key].label;
 const words=text.split(" "),lines=[""];for(const w of words){if(lines.at(-1)&&lines.at(-1).length+w.length>17)lines.push(w);else lines[lines.length-1]+=(lines.at(-1)?" ":"")+w;}
 return element(key,'<g transform="translate('+x+' '+y+')">'+art+'<text class="station-label" text-anchor="middle">'+lines.map((s,i)=>'<tspan x="0" y="'+(32+i*17)+'">'+s+'</tspan>').join("")+'</text></g>',"station");
}
function pipe(a,b,key,color,offset=0,money=false,caption=""){
 const dx=b[0]-a[0],dy=b[1]-a[1],len=Math.hypot(dx,dy),ux=dx/len,uy=dy/len;
 const at=t=>[a[0]+dx*t-uy*offset,a[1]+dy*t+ux*offset];
 const d='M'+at(.14)+' L'+at(.86),mid=at(.50);
 const arrow='<path transform="translate('+at(.65)+') rotate('+Math.atan2(dy,dx)*180/Math.PI+')" d="M-4 -4 L3 0 L-4 4" fill="none" stroke="white" stroke-width="2"/>';
 return element(key,'<path class="hit" d="'+d+'"/><path class="conduit" d="'+d+'" stroke="'+color+'"/>'+(money?'<path class="travel" d="'+d+'"/>':'')+arrow+(caption?'<text x="'+mid[0]+'" y="'+(mid[1]-9)+'" class="edge-label">'+caption+'</text>':''),"pipe");
}
const short={households:"Households",business:"Firms",worldreceipts:"Receipts from abroad",worldpayments:"Payments abroad",currentgov:"Current spending",receipts:"Current receipts",profit:"Domestic profits",capital:"Capital account",supplements:"Supplements",capitaltransfers:"Capital transfers",nonres:"Nonresidential",pay:"Compensation",taxes:"Net taxes",personal:"Personal income",retained:"Retained earnings",benefits:"Benefit funds",insurance:"Social insurance"};
function scene(s){
 const circ=s.type==="circuit",branch=s.type==="branches",tree=s.type==="tree",bal=s.type==="balance";
 const pos=circ?[[87,219],[300,104],[513,219],[300,340]]:bal?[[94,221],[300,121],[506,221]]:tree?[[95,221],[288,139],[286,297],[503,99],[503,235]]:branch?[[302,220],[104,124],[497,124],[105,303],[499,303]]:[[82,205],[234,97],[288,230],[496,143],[499,306]];
 const n=s.nodes;
 let p='';
 if(circ){
  for(const [a,b,k] of [[0,1,"c"],[1,2,"c"],[2,3,"pay"],[3,0,"pay"]])p+=pipe(pos[a],pos[b],k,"#385acb",9,true);
  for(const [a,b,k] of [[2,1,"physical"],[1,0,"physical"],[0,3,"resources"],[3,2,"resources"]])p+=pipe(pos[a],pos[b],k,"#1b827a",9,true);
 }else{
  const edges=bal?[[0,1],[2,1]]:tree?[[0,1],[0,2],[1,3],[1,4]]:branch?[[0,1],[0,2],[0,3],[0,4]]:[[0,1],[0,2],[2,3],[2,4]];
  for(const [a,b] of edges.filter(([a,b])=>a<n.length&&b<n.length))p+=pipe(pos[a],pos[b],n[bal?a:b],a===2||b===2?"#248980":"#4664c5",0,true);
 }
 if(circ){
   p+='<text x="300" y="198" text-anchor="middle" fill="#48566a" font-size="13">Domestic production</text>';
   for(const [key,x,color] of [["gdp",253,"#3456bb"],["gdi",311,"#18746d"]]){
     p+=element(key,'<rect x="'+x+'" y="207" width="49" height="28" fill="'+color+'"/><text x="'+(x+24.5)+'" y="226" text-anchor="middle" fill="white" font-weight="700">'+key.toUpperCase()+'</text>',"measure");
   }
 }
 const backdrop='<defs><pattern id="plane" width="56" height="24" patternUnits="userSpaceOnUse"><path d="M0 0L56 24 M0 24L56 0" stroke="#c9d2df" stroke-width=".8"/></pattern></defs><path d="M-70 208L303 42 676 208 303 384Z" fill="#e4e9f1"/><path d="M-70 208L303 42 676 208 303 384Z" fill="url(#plane)"/>';
 return '<svg class="scene" viewBox="0 0 600 405" role="group" aria-label="'+s.title+' interactive diagram">'+backdrop+p+n.map((k,j)=>station(k,pos[j],["blue","teal","orange","gold","blue"][j],circ?["homes","market","works","bank"][j]:["bank","market","works","homes","market"][j],short[k])).join("")+'</svg>';
}

function sectorScene(){
 const positions={households:[85,204],business:[313,204],government:[205,79],capital:[205,334],foreign:[519,204]};
 const flows=[
  ["households","business","c","Spending"],["business","households","pay","Pay"],
  ["households","government","ptax","Taxes"],["government","households","social","Benefits"],
  ["government","business","g","Purchases"],["households","capital","saving","Saving"],
  ["capital","business","i","Investment"],["foreign","business","exports","Export receipts"],["business","foreign","imports","Import payments"]
 ];
 const paths=flows.map(([from,to,key,label],i)=>{
  const a=positions[from],b=positions[to],color=i%2?palette.teal[0]:palette.blue[0];
  return pipe(a,b,key,color,9,true).replace('<title>'+accounts[key].label+'</title>','<title>'+label+' · '+accounts[key].label+'</title>');
 }).join("");
 const art=Object.keys(positions).map((k,i)=>station(k,positions[k],["blue","orange","gold","teal","blue"][i],["homes","works","bank","bank","market"][i],{business:"Firms",capital:"Capital account"}[k])).join("");
 return '<svg class="scene" viewBox="0 0 600 405" role="group" aria-label="Selected transactions in the extended circular flow"><defs><pattern id="sector-grid" width="56" height="24" patternUnits="userSpaceOnUse"><path d="M0 0L56 24 M0 24L56 0" stroke="#c9d2df" stroke-width=".8"/></pattern></defs><path d="M-70 208L303 42 676 208 303 384Z" fill="#e4e9f1"/><path d="M-70 208L303 42 676 208 303 384Z" fill="url(#sector-grid)"/>'+paths+art+'</svg>';
}
