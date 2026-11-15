const assert=require('node:assert/strict');
const fs=require('node:fs');const math=require('../piece.js');
const fixtures=JSON.parse(fs.readFileSync(process.argv[2]));
let worst=0;
for(const f of fixtures.cases){
 const input=Array.isArray(f.values)?f.values:[f.values];
 const a=math.retained(input,f.trim).values;
 assert.deepEqual(a,Array.isArray(f.retained)?f.retained:(f.retained===undefined?[]:[f.retained]));
 if(f.error){assert.throws(()=>math.density(a,f.kernel));continue;}
 const d=math.density(a,f.kernel,f.from,f.to);
 assert.ok(Math.abs(d.bw-f.bw)<1e-12,`${f.name}: bandwidth`);
 for(let i=0;i<512;i++){
  assert.ok(Math.abs(d.x[i]-f.x[i])<1e-11,`${f.name}: x grid`);
  const error=Math.abs(d.y[i]-f.y[i]);worst=Math.max(worst,error);
  assert.ok(error<1e-8*Math.max(1,Math.abs(f.y[i])),`${f.name} trim${f.trim} ${f.kernel} y[${i}]: ${d.y[i]} != ${f.y[i]}`);
 }
}
assert.throws(()=>math.retained([0,NaN],3));assert.throws(()=>math.retained([0,1],51));
console.log(`${fixtures.cases.length} R fixture cases passed; worst absolute density error ${worst}; R ${fixtures.r_version}`);
