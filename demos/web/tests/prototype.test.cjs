const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const P=fs.existsSync(__dirname+'/../public/prototype.js')?require('../public/prototype.js'):{};

test('photograph maps only the five observed components and gives each a separate comfortable target',()=>{
  assert.equal(typeof P.markerLayout,'function','Prototype photograph mapping is missing');
  assert.deepEqual(Object.keys(P.parts),['controller','driver','motor','battery','power']);
  for(const width of [248,280,340]){
    const markers=P.markerLayout(width),height=width*P.crop.height/P.crop.width;
    for(const m of markers){
      assert(m.x>=22&&m.x<=width-22&&m.y>=22&&m.y<=height-22);
      for(const other of markers)if(other.part!==m.part)assert(Math.abs(other.x-m.x)>=44||Math.abs(other.y-m.y)>=44,`${m.part}/${other.part} touch targets overlap at ${width}`);
    }
  }
  assert.equal(P.selection('shell'),'');assert.equal(P.selection('strap'),'');
  assert.match(P.selection('driver'),/polygon/);
});
