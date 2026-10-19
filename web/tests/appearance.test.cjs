const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const model=fs.existsSync(__dirname+'/../public/appearance.js')?require('../public/appearance.js'):{};
const at=(h,m=0)=>new Date(2026,9,16,h,m,0);

test('automatic wallpaper follows the device local clock through all four scenes',()=>{
  assert.equal(typeof model.resolveAppearance,'function','Time-aware wallpaper is not implemented');
  for(const [hour,scene] of [[0,'night'],[6,'morning'],[12,'day'],[18,'dusk'],[22,'night']]){
    const result=model.resolveAppearance('auto',at(hour));
    assert.equal(result.phase,scene);
    assert.equal(result.from,result.to);
  }
});
test('an hour-long transition blends neighboring scenes without jumps',()=>{
  assert.equal(typeof model.resolveAppearance,'function','Time-aware wallpaper is not implemented');
  const start=model.resolveAppearance('auto',at(8));
  const middle=model.resolveAppearance('auto',at(8,30));
  const finish=model.resolveAppearance('auto',at(9));
  assert.equal(start.from,'morning');assert.equal(start.to,'day');assert.equal(start.mix,0);
  assert.equal(middle.mix,.5);assert.equal(finish.phase,'day');
  assert.equal(model.resolveAppearance('auto',at(20,59)).to,'night');
});
test('manual scenes stay fixed and older or invalid preferences fall back to automatic',()=>{
  assert.equal(typeof model.resolveAppearance,'function','Time-aware wallpaper is not implemented');
  for(const scene of ['morning','day','dusk','night']){
    const result=model.resolveAppearance(scene,at(0));
    assert.equal(result.from,scene);assert.equal(result.to,scene);assert.equal(result.phase,scene);
  }
  for(const old of [undefined,null,'sunset',{},''])assert.equal(model.resolveAppearance(old,at(12)).mode,'auto');
});
