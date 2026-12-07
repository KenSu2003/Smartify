const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const E=fs.existsSync(__dirname+'/../public/experience.js')?require('../public/experience.js'):{};

test('welcome pauses offscreen and manual entry prevents a second automatic navigation',()=>{
  assert.equal(typeof E.createIntro,'function');
  let now=0,id=0,finishes=[];const timers=new Map();
  const intro=E.createIntro({now:()=>now,schedule:(fn,delay)=>{timers.set(++id,{fn,at:now+delay});return id;},unschedule:n=>timers.delete(n),onFinish:manual=>finishes.push(manual)});
  const advance=ms=>{now+=ms;for(const [key,timer] of [...timers])if(timer.at<=now){timers.delete(key);timer.fn();}};
  advance(1000);intro.pause();advance(10000);assert.deepEqual(finishes,[]);
  intro.resume();advance(500);assert.deepEqual(finishes,[]);
  intro.finish(true);advance(10000);intro.resume();intro.finish(false);
  assert.deepEqual(finishes,[true]);assert.equal(timers.size,0);
});

test('welcome enters the app automatically without a button press',()=>{
  assert.equal(typeof E.createIntro,'function');
  let tick,finished=false;
  E.createIntro({now:()=>0,schedule:fn=>{tick=fn;return 1;},unschedule:()=>{},onFinish:()=>{finished=true;}});
  tick();assert.equal(finished,true);
});

test('a new navigation cancels old motion and Reduce Motion cancels all spatial animation',()=>{
  assert.equal(typeof E.createMotion,'function');
  const started=[];
  const page={animate:()=>{const animation={cancelled:false,cancel(){this.cancelled=true;},finished:Promise.resolve()};started.push(animation);return animation;}};
  const motion=E.createMotion();
  motion.run({from:'home',to:'alarm',page});assert.equal(started.length,1);
  motion.run({from:'alarm',to:'devices',page});assert.equal(started[0].cancelled,true);
  motion.run({from:'devices',to:'home',page,reduced:true});
  assert.equal(started[1].cancelled,true);assert.equal(started.length,2);
});

test('pages remain usable when the animation API is unavailable',()=>{
  assert.equal(typeof E.createMotion,'function');
  const motion=E.createMotion();
  assert.doesNotThrow(()=>motion.run({from:'home',to:'explore',page:{},model:{getBoundingClientRect:()=>({left:0,top:0,width:320,height:254})},before:{left:0,top:0,width:320,height:168}}));
  assert.doesNotThrow(()=>motion.cancel());
});
