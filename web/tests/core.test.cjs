const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const modelPath=__dirname+'/../public/core.js';
const core=fs.existsSync(modelPath)?require(modelPath):{};
const now=1792170000000;
test('primary and alert routes preserve an alarm draft',()=>{
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:495},now);
  for(const screen of ['history','bracelet','alerts','alarm','home']){
    s=core.reduce(s,{type:'NAV',screen},now);
    assert.equal(s.screen,screen);assert.equal(s.draft.minute,495);assert.equal(s.hasDraft,true);
  }
});
test('reading an unchanged time does not create a draft',()=>{
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:420},now);
  assert.equal(s.hasDraft,false);
});
test('confirmed dates and recoverable drafts stay fixed across midnight',()=>{
  const firstDay=Date.parse('2026-10-16T16:00:00Z');
  const nextDay=Date.parse('2026-10-17T16:00:00Z');
  let s=core.reduce(core.createState(firstDay),{type:'EDIT'},firstDay);
  s=core.reduce(s,{type:'DRAFT',day:2},firstDay);
  s=core.reduce(s,{type:'SAVE'},firstDay);
  s=core.reduce(s,{type:'CONFIRMED'},firstDay);
  assert.equal(s.saved.date,'2026-10-18');
  assert.equal(core.restore(s,nextDay).saved.date,'2026-10-18');
  s=core.reduce(s,{type:'FINISH'},firstDay);
  s=core.reduce(s,{type:'EDIT'},firstDay);
  s=core.reduce(s,{type:'DRAFT',day:3},firstDay);
  assert.equal(core.restore(s,nextDay).draft.date,'2026-10-19');
});
test('unsaved changes never replace the confirmed alarm',()=>{
  assert.equal(typeof core.createState,'function','Demo state model is not implemented');
  let s=core.createState(now);s=core.reduce(s,{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:500},now);
  assert.equal(s.saved.minute,420);assert.equal(s.draft.minute,500);
  s=core.reduce(s,{type:'SAVE'},now);assert.equal(s.phase,'saving');assert.equal(s.saved.minute,420);
  s=core.reduce(s,{type:'CONFIRMED'},now+1000);assert.equal(s.saved.minute,500);assert.equal(s.phase,'saved');
});
test('canceling an edit preserves the old alarm and ends setup',()=>{
  assert.equal(typeof core.createState,'function');
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:600},now);
  s=core.reduce(s,{type:'CANCEL'},now);
  assert.equal(s.saved.minute,420);assert.equal(s.draft.minute,420);assert.equal(s.connection,'disconnected');assert.equal(s.screen,'home');
});
test('reconnection verifies a completed write without making the user save it again',()=>{
  assert.equal(typeof core.createState,'function');
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:480},now);
  s=core.reduce(s,{type:'SAVE'},now);s=core.reduce(s,{type:'UNCERTAIN'},now);
  assert.equal(s.saved.minute,420);assert.equal(s.draft.minute,480);assert.equal(s.connection,'disconnected');
  s=core.reduce(s,{type:'RECONNECT'},now);assert.equal(s.phase,'checking');assert.equal(s.saved.minute,420);
  s=core.reduce(s,{type:'READBACK',record:{minute:480,day:1,date:s.draft.date}},now+2000);
  assert.equal(s.phase,'saved');assert.equal(s.hasDraft,false);assert.equal(s.pendingCheck,false);
  s=core.reduce(s,{type:'FINISH'},now+3000);
  assert.equal(s.saved.minute,480);assert.equal(s.screen,'home');assert.equal(s.connection,'disconnected');
});
test('readback of a different alarm preserves the draft and requires a deliberate save',()=>{
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:480},now);
  s=core.reduce(s,{type:'SAVE'},now);s=core.reduce(s,{type:'UNCERTAIN'},now);
  s=core.reduce(s,{type:'RECONNECT'},now);
  s=core.reduce(s,{type:'READBACK',record:{minute:435,day:1,date:s.draft.date}},now+1000);
  assert.equal(s.saved.minute,435);assert.equal(s.draft.minute,480);
  assert.equal(s.phase,'editing');assert.equal(s.hasDraft,true);assert.equal(s.pendingCheck,false);
});
test('an unresolved save survives leaving and reloading without becoming confirmed',()=>{
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:480},now);
  s=core.reduce(s,{type:'SAVE'},now);s=core.reduce(s,{type:'UNCERTAIN'},now);
  s=core.reduce(s,{type:'LATER'},now);
  s=core.restore(s,now+1000);
  assert.equal(s.pendingCheck,true);assert.equal(s.saved.minute,420);assert.equal(s.draft.minute,480);
  s=core.reduce(s,{type:'EDIT'},now+1000);
  assert.equal(s.phase,'checking');
});
test('invalid or late readback cannot overwrite a confirmed alarm',()=>{
  const original=core.createState(now);
  assert.deepEqual(core.reduce(original,{type:'READBACK',record:{minute:480,day:1,date:original.saved.date}},now),original);
  let s=core.reduce(original,{type:'EDIT'},now);
  s=core.reduce(s,{type:'DRAFT',minute:480},now);s=core.reduce(s,{type:'SAVE'},now);
  s=core.reduce(s,{type:'UNCERTAIN'},now);s=core.reduce(s,{type:'RECONNECT'},now);
  s=core.reduce(s,{type:'READBACK',record:{minute:NaN,day:1,date:'bad'}},now);
  assert.equal(s.phase,'uncertain');assert.equal(s.saved.minute,420);assert.equal(s.pendingCheck,true);
});
test('invalid picker values cannot enter state',()=>{
  assert.equal(typeof core.createState,'function');
  let s=core.reduce(core.createState(now),{type:'EDIT'},now);
  for(const minute of [-1,1440,NaN,1.5]) assert.throws(()=>core.reduce(s,{type:'DRAFT',minute},now));
  for(const day of [0,8,1.2]) assert.throws(()=>core.reduce(s,{type:'DRAFT',day},now));
});
test('confirmation outside a saving transaction is ignored',()=>{
  assert.equal(typeof core.createState,'function');const s=core.createState(now);
  assert.deepEqual(core.reduce(s,{type:'CONFIRMED'},now),s);
});
test('patterns retain finite published timing and can be taught without BLE',()=>{
  assert.ok(core.patterns,'Patterns are not implemented');
  assert.deepEqual(core.patterns.doorbell.segments,[150,150,150]);
  assert.deepEqual(core.patterns.smoke.segments,[300,150,300,150,300,150]);
  assert.deepEqual(core.patterns.wake.segments,[500,500,500,500,500,500]);
  assert.equal(core.patterns.wake.segments.reduce((a,b)=>a+b),3000);
});
test('restored state sanitizes values and never restores a live setup session',()=>{
  assert.equal(typeof core.restore,'function');
  const s=core.restore({saved:{minute:-5},connection:'setup',phase:'saving'},now);
  assert.equal(s.saved.minute,420);assert.equal(s.connection,'disconnected');assert.equal(s.screen,'home');
});
