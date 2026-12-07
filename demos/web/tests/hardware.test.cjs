const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const H=fs.existsSync(__dirname+'/../public/hardware.js')?require('../public/hardware.js'):{};

test('the signal explanation follows controller, haptic driver and motor, then stops',()=>{
  assert.equal(typeof H.traceAt,'function','Signal-path model is missing');
  for(const [elapsed,part,done] of [[0,'controller',false],[699,'controller',false],[700,'driver',false],[1399,'driver',false],[1400,'motor',false],[2399,'motor',false],[2400,'motor',true]]){
    const step=H.traceAt(elapsed);assert.equal(step.part,part);assert.equal(step.done,done);
  }
});

test('selection highlights only the electrical links incident to that component',()=>{
  assert.equal(typeof H.activeLinks,'function','Component-to-wire selection is missing');
  assert.deepEqual(H.activeLinks('driver'),['control','drive']);
  assert.deepEqual(H.activeLinks('power'),['battery','supply']);
  assert.deepEqual(H.activeLinks('motor'),['drive']);
  assert.deepEqual(H.activeLinks('shell'),[]);
  assert.deepEqual(H.activeLinks('unknown'),[]);
});
