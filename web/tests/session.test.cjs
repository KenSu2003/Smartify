const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const S=fs.existsSync(__dirname+'/../public/session.js')?require('../public/session.js'):{};
const now=Date.parse('2026-10-21T14:00:00Z');
const event={id:'device-1:7',kind:'doorbell',at:now-1000};
function session(){assert.equal(typeof S.createState,'function','Browser session model is required');return S.createState(now);}
function connect(s){s=S.reduce(s,{type:'SCAN'});s=S.reduce(s,{type:'FOUND',token:s.token});s=S.reduce(s,{type:'SELECT',id:'demo-bracelet'});s=S.reduce(s,{type:'CONNECT'});return S.reduce(s,{type:'CONNECTED',token:s.token},now);}

test('scan requires explicit selection and ignores discoveries from a cancelled scan',()=>{
 let s=session();assert.equal(s.connection,'disconnected');s=S.reduce(s,{type:'CONNECT'});assert.equal(s.connection,'disconnected');
 s=S.reduce(s,{type:'SCAN'});const token=s.token;s=S.reduce(s,{type:'DISCONNECT'});s=S.reduce(s,{type:'FOUND',token});assert.deepEqual(s.devices,[]);
 s=connect(s);assert.equal(s.connection,'connected');assert.equal(s.selected,'demo-bracelet');
});
test('late connection completion cannot reconnect a disconnected session',()=>{
 let s=connect(session());const token=s.token;s=S.reduce(s,{type:'DISCONNECT'});s=S.reduce(s,{type:'CONNECTED',token});assert.equal(s.connection,'disconnected');
});
test('each source is independent and offline preferences wait for readback',()=>{
 let s=session();s=S.reduce(s,{type:'SET_RULE',key:'calls',enabled:false});s=S.reduce(s,{type:'SET_RULE',key:'whatsapp',enabled:false});
 assert.equal(s.desired.calls,false);assert.equal(s.desired.messages,true);assert.equal(s.desired.mail,true);assert.equal(s.desired.whatsapp,false);assert.equal(s.confirmed.calls,true);assert.equal(S.settingsStatus(s),'Queued for connection');
 s=connect(s);assert.equal(S.settingsStatus(s),'Saving…');s=S.reduce(s,{type:'RULES_CONFIRMED',token:s.token,revision:s.revision},now);assert.equal(s.confirmed.calls,false);assert.equal(S.settingsStatus(s),'Saved');
});
test('stale settings acknowledgements never confirm newer edits or a disconnected session',()=>{
 let s=connect(session());s=S.reduce(s,{type:'SET_RULE',key:'fire',enabled:false});const old=s.revision;
 s=S.reduce(s,{type:'SET_RULE',key:'sound',enabled:false});s=S.reduce(s,{type:'RULES_CONFIRMED',token:s.token,revision:old},now);assert.equal(s.confirmed.fire,true);assert.equal(S.settingsStatus(s),'Saving…');
 const token=s.token,revision=s.revision;s=S.reduce(s,{type:'DISCONNECT'});s=S.reduce(s,{type:'RULES_CONFIRMED',token,revision},now);assert.equal(s.confirmed.fire,true);assert.equal(S.settingsStatus(s),'Queued for connection');
});
test('refresh deduplicates device events and excludes notification contents',()=>{
 let s=connect(session());s=S.reduce(s,{type:'SYNC',token:s.token,events:[{...event,title:'private title',body:'private content'},event,{...event,id:'device-1:8',at:now}]},now);
 s=S.reduce(s,{type:'SYNC',token:s.token,events:[event]},now);assert.equal(s.history.filter(e=>e.id==='device-1:7').length,1);assert.equal(s.history[0].id,'device-1:8');assert.deepEqual(s.history.find(e=>e.id==='device-1:7'),event);assert.equal(s.checkedAt,now);
});
test('reload retains offline history and pending rules without restoring a live connection',()=>{
 let s=connect(session());s=S.reduce(s,{type:'SYNC',token:s.token,events:[event]},now);s=S.reduce(s,{type:'SET_RULE',key:'alarm',enabled:false});
 s=S.restore(JSON.parse(JSON.stringify(s)),now);assert.equal(s.connection,'disconnected');assert.equal(s.desired.alarm,false);assert.equal(s.confirmed.alarm,true);assert.ok(s.history.some(e=>e.id===event.id));assert.equal(S.settingsStatus(s),'Queued for connection');
});
test('malformed storage and malformed history cannot enter the UI',()=>{
 session();const s=S.restore({version:1,desired:{calls:'false'},history:[null,{id:'x',kind:'other',at:now},{id:'a',kind:'calls',at:'bad'}]},now);
 assert.equal(s.desired.calls,true);assert.deepEqual(s.history,[]);
});
test('a disabled source suppresses a simulated event while other sources still arrive',()=>{
 let s=connect(session());s=S.reduce(s,{type:'SET_RULE',key:'doorbell',enabled:false});s=S.reduce(s,{type:'RULES_CONFIRMED',token:s.token,revision:s.revision},now);
 const before=s.history.length;s=S.reduce(s,{type:'DEMO_EVENT',kind:'doorbell'},now);assert.equal(s.history.length,before);assert.equal(s.result,'Doorbell is off');
 s=S.reduce(s,{type:'DEMO_EVENT',kind:'calls'},now);assert.equal(s.history.length,before+1);assert.equal(s.history[0].kind,'calls');
});
