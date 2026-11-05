// Script integration with a small DOM boundary. Layout and canvas need browser QA.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');

function boot(saved,start=0,search=""){
  let clock=start,nextId=0,html='',cache=new Map(),snapshot=saved;
  const timers=new Map(),events={},documentEvents={};
  const classes=()=>{const set=new Set();return {add:x=>set.add(x),remove:x=>set.delete(x),contains:x=>set.has(x),toggle:(x,on)=>on?set.add(x):set.delete(x)};};
  const element=()=>({dataset:{},style:{},classList:classes(),children:[],value:'',textContent:'',setAttribute(){},focus(){document.activeElement=this;},addEventListener(){},removeEventListener(){}});
  const page=element(),screen=element(),modal=element(),notice=element(),toast=element();
  const content={get innerHTML(){return html;},set innerHTML(value){html=value;cache=new Map();},firstElementChild:page};
  function query(selector){
    const fixed={'.sf-content':content,'.sf-screen':screen,'.sf-modal-host':modal,'.sf-announcement':notice,'.sf-toast-host':toast};
    if(fixed[selector])return fixed[selector];
    if(cache.has(selector))return cache.get(selector);
    const id=selector.startsWith('#')?selector.slice(1):null;
    const found=id?html.match(new RegExp('<[^>]+id="'+id+'"[^>]*>')):selector.startsWith('[')?html.includes(selector.slice(1,-1)):html.includes(selector.slice(1));
    if(!found)return null;
    const el=element();
    if(id){el.id=id;el.value=found[0].match(/value="([^"]*)"/)?.[1]||'';if(id==='sf-period')el.value=html.includes('<option selected>PM')?'PM':'AM';if(id==='sf-event-source')el.value='calls';}
    if(selector==='.sf-bracelet-canvas')el.getBoundingClientRect=()=>({left:0,top:0,width:320,height:234});
    cache.set(selector,el);return el;
  }
  const root={...element(),isConnected:true,contains:x=>!!x,querySelector:query,querySelectorAll:()=>[],addEventListener:(name,fn)=>{events[name]=fn;}};
  const document={hidden:false,activeElement:null,getElementById:()=>root,addEventListener:(name,fn)=>{documentEvents[name]=fn;}};
  const schedule=(fn,delay=0)=>{timers.set(++nextId,{fn,at:clock+delay});return nextId;};
  const wall=Date.parse('2026-10-21T16:00:00Z');class ClockDate extends Date{static now(){return wall+clock;}}
  const window={location:{search},matchMedia:()=>({matches:false,addEventListener(){}})};
  const context=vm.createContext({URLSearchParams,window,document,Date:ClockDate,Intl,performance:{now:()=>clock},localStorage:{getItem:()=>saved?JSON.stringify(saved):null,setItem:(_key,value)=>{snapshot=JSON.parse(value);}},setTimeout:schedule,clearTimeout:id=>timers.delete(id),setInterval:()=>0,clearInterval(){},requestAnimationFrame:fn=>schedule(()=>fn(clock),16),cancelAnimationFrame:id=>timers.delete(id)});
  for(const name of ['core','appearance','hardware','prototype','bracelet','experience','comparison','session','session-views','app'])vm.runInContext(fs.readFileSync(__dirname+'/../public/'+name+'.js','utf8'),context,{filename:name+'.js'});
  const advance=ms=>{const until=clock+ms;let count=0;while(true){const next=[...timers].filter(([,t])=>t.at<=until).sort((a,b)=>a[1].at-b[1].at)[0];if(!next)break;if(++count>2000)throw Error('Unbounded animation');clock=next[1].at;timers.delete(next[0]);next[1].fn();}clock=until;};
  const click=(action,extra={})=>{assert(html.includes('data-action="'+action+'"'),'Missing visible action: '+action);const button={dataset:{action,...extra},closest(){return this;}};events.click({target:button});};
  const change=(id,value)=>{const field=query('#'+id);assert(field,'Missing input: '+id);field.value=value;events.change({target:field});};
  return {click,change,advance,query,root,screen,document,events,documentEvents,get html(){return html;},get saved(){return snapshot;}};
}
function connect(app){app.click('bracelet');app.click('scan');app.advance(700);app.click('select-device',{device:'demo-bracelet'});app.click('connect');app.advance(800);}

test('connection screens close their containers before sibling actions',()=>{
  const app=boot();app.click('enter');
  for(const route of ['home','bracelet']){
    if(route==='bracelet')app.click('bracelet');
    let depth=0;
    for(const tag of app.html.match(/<\/?div(?:\s[^>]*|)>/g)||[]){depth+=tag.startsWith('</')?-1:1;assert.ok(depth>=0,'Unexpected closing container');}
    assert.equal(depth,0,route+' has an unclosed container');
  }
});

test('entry lasts 2.5 seconds and keyboard focus pauses automatic entry',()=>{
  const app=boot();assert.equal(app.screen.dataset.screen,'welcome');assert.match(app.html,/Ken Su/);
  app.advance(1000);app.events.focusin();app.advance(10000);assert.equal(app.screen.dataset.screen,'welcome');
  app.events.focusout({relatedTarget:null});app.advance(1499);assert.equal(app.screen.dataset.screen,'welcome');app.advance(1);assert.equal(app.screen.dataset.screen,'home');
  assert.doesNotMatch(app.html,/<canvas/);assert.match(app.html,/Recent events/);
});
test('background return shows Welcome and restores the editor route and typed draft',()=>{
  const app=boot();app.click('enter');app.click('nav',{screen:'alarm'});app.click('edit');
  app.query('#sf-hour').value='9';app.query('#sf-minute').value='25';
  app.document.hidden=true;app.documentEvents.visibilitychange();app.advance(2000);
  app.document.hidden=false;app.documentEvents.visibilitychange();assert.equal(app.screen.dataset.screen,'welcome');app.advance(2500);
  assert.equal(app.screen.dataset.screen,'editor');assert.equal(app.saved.state.draft.minute,565);assert.equal(app.saved.state.saved.minute,420);
});
test('Welcome preserves a partially typed picker value for correction',()=>{
  const app=boot();app.click('enter');app.click('nav',{screen:'alarm'});app.click('edit');
  app.query('#sf-hour').value='';app.query('#sf-minute').value='3';
  app.document.hidden=true;app.documentEvents.visibilitychange();app.document.hidden=false;app.documentEvents.visibilitychange();app.advance(2500);
  assert.equal(app.query('#sf-hour').value,'');assert.equal(app.query('#sf-minute').value,'3');
});
test('a settings confirmation preserves alarm fields edited on another screen',()=>{
  const app=boot();app.click('enter');connect(app);app.click('alerts');
  app.events.change({target:{dataset:{rule:'messages'},checked:false}});
  app.click('bracelet');app.click('nav',{screen:'alarm'});app.click('edit');
  app.query('#sf-hour').value='9';app.query('#sf-minute').value='25';app.advance(700);
  assert.equal(app.query('#sf-hour').value,'9');assert.equal(app.query('#sf-minute').value,'25');assert.equal(app.saved.state.draft.minute,565);
  assert.equal(app.saved.session.confirmed.messages,false);
});
test('connection completion preserves an incomplete alarm field for correction',()=>{
  const app=boot();app.click('enter');app.click('bracelet');app.click('scan');app.advance(700);app.click('select-device',{device:'demo-bracelet'});app.click('connect');
  app.click('nav',{screen:'alarm'});app.click('edit');app.query('#sf-hour').value='';app.query('#sf-minute').value='3';app.advance(800);
  assert.equal(app.query('#sf-hour').value,'');assert.equal(app.query('#sf-minute').value,'3');assert.equal(app.saved.session.connection,'connected');
});
test('connection and queued alert changes confirm only after readback, then remain saved on reload',()=>{
  const app=boot();app.click('enter');app.click('alerts');
  app.events.change({target:{dataset:{rule:'messages'},checked:false}});assert.match(app.html,/Queued for connection/);
  connect(app);app.click('alerts');assert.match(app.html,/Saving…/);app.advance(699);assert.equal(app.saved.session.confirmed.messages,true);
  app.advance(1);assert.match(app.html,/Saved/);assert.equal(app.saved.session.confirmed.messages,false);
  const reopened=boot(app.saved);reopened.click('enter');assert.equal(reopened.saved.session.connection,'disconnected');reopened.click('alerts');assert.match(reopened.html,/Saved/);assert.equal(reopened.saved.session.desired.messages,false);
});
test('history refresh adds no duplicates and a simulated alert persists offline',()=>{
  const app=boot(null,0,'?developer=1');app.click('enter');connect(app);app.click('refresh');app.click('refresh');assert.equal(app.saved.session.history.length,3);
  app.click('nav',{screen:'history'});app.change('sf-event-source','doorbell');app.click('simulate');assert.equal(app.saved.session.history.length,4);
  app.click('nav',{screen:'bracelet'});app.click('disconnect');app.click('nav',{screen:'history'});assert.match(app.html,/4 saved events/);assert.match(app.html,/available offline/);
  const reopened=boot(app.saved,5000);reopened.click('enter');reopened.click('nav',{screen:'history'});assert.match(reopened.html,/4 saved events/);
});
test('lost alarm confirmation survives reload and reconnect verifies the existing write',()=>{
  const app=boot(null,0,'?developer=1');app.click('enter');app.click('settings');app.events.change({target:{id:'sf-failure',dataset:{},checked:true}});app.click('home');app.click('nav',{screen:'alarm'});app.click('edit');app.change('sf-hour','9');app.click('save');app.advance(1500);
  assert.equal(app.saved.state.phase,'uncertain');assert.equal(app.saved.state.saved.minute,420);app.click('later');
  const reopened=boot(app.saved);reopened.click('enter');reopened.click('edit');assert.equal(reopened.saved.state.phase,'checking');reopened.advance(2200);
  assert.equal(reopened.screen.dataset.screen,'home');assert.equal(reopened.saved.state.saved.minute,540);assert.equal(reopened.saved.state.hasDraft,false);
});

test('regular navigation hides the explorer, including a restored developer route',()=>{
  const app=boot();app.click('enter');app.click('bracelet');
  assert.doesNotMatch(app.html,/data-action="explore"|Concept &amp; prototype|3D model/);
  app.click('nav',{screen:'home'});app.click('settings');assert.doesNotMatch(app.html,/data-action="explore"/);
  const saved=app.saved;saved.state.screen='explore';
  const reopened=boot(saved);reopened.click('enter');assert.equal(reopened.screen.dataset.screen,'home');
  reopened.click('nav',{screen:'explore'});assert.equal(reopened.screen.dataset.screen,'home');
});
test('developer link opens the preserved explorer only with explicit opt-in',()=>{
  const app=boot(null,0,'?developer=1');app.click('enter');app.click('settings');
  assert.match(app.html,/data-action="explore"/);app.click('explore');assert.equal(app.screen.dataset.screen,'explore');
  assert.match(app.html,/Inside/);
});

test('simulation tools are available only through the developer entry',()=>{
  const app=boot();app.click('enter');app.click('settings');
  assert.doesNotMatch(app.html,/Demo tools|Reset demo|Interrupt next save/);
  app.click('home');app.click('nav',{screen:'history'});
  assert.doesNotMatch(app.html,/Simulate alert|Try an alert/);
  const development=boot(null,0,'?developer=1');development.click('enter');development.click('settings');
  assert.match(development.html,/Reset demo/);
  development.click('home');development.click('nav',{screen:'history'});
  assert.match(development.html,/Simulate alert/);
});
