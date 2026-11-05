(function(scope){
  'use strict';
  function createIntro({onFinish,delay=2800,now=()=>performance.now(),schedule=setTimeout,unschedule=clearTimeout}){
    let remaining=delay,started=0,timer=null,done=false;
    function finish(manual=false){if(done)return;done=true;if(timer!==null)unschedule(timer);timer=null;onFinish(manual);}
    function pause(){if(done||timer===null)return;unschedule(timer);timer=null;remaining=Math.max(0,remaining-(now()-started));}
    function resume(){if(done||timer!==null)return;started=now();timer=schedule(()=>finish(false),remaining);}
    resume();return {finish,pause,resume};
  }
  function createMotion(){
    const active=new Set(),ease='cubic-bezier(0.16, 1, 0.3, 1)';
    function cancel(){for(const animation of active)animation.cancel();active.clear();}
    function animate(element,frames,options){
      if(typeof element?.animate!=='function')return;
      try{const animation=element.animate(frames,{easing:ease,fill:'none',...options});active.add(animation);animation.finished?.then(()=>active.delete(animation),()=>active.delete(animation));}catch{}
    }
    function run({from,to,page,model,before,reduced=false}){
      cancel();if(reduced||!from||from===to)return;
      const shared=before&&model&&['home','explore','welcome'].includes(from)&&['home','explore'].includes(to);
      if(shared){
        const box=model.getBoundingClientRect();
        if(box.width&&box.height){
          const dx=before.left+before.width*.5-box.left-box.width*.5,dy=before.top+before.height*.52-box.top-box.height*.52;
          const scale=Math.min(before.width*.43,before.height*.36)/Math.min(box.width*.43,box.height*.36);
          animate(model,[{transformOrigin:'50% 52%',transform:`translate(${dx}px,${dy}px) scale(${scale})`},{transformOrigin:'50% 52%',transform:'none'}],{duration:420});
        }
        for(const child of page?.children||[])if(!child.contains(model))animate(child,[{opacity:.25,transform:'translateY(7px)'},{opacity:1,transform:'none'}],{duration:320});
        return;
      }
      if(from==='welcome'){animate(page,[{opacity:0},{opacity:1}],{duration:280});return;}
      const tabs=['home','history','alarm','bracelet'];
      const backwards=to==='home'||(tabs.includes(from)&&tabs.includes(to)&&tabs.indexOf(to)<tabs.indexOf(from))||to==='editor'&&from==='guide';
      const children=Array.from(page?.children||[]).filter(child=>!child.classList?.contains('sf-tabbar'));
      for(const target of children.length?children:[page])animate(target,[{opacity:.65,transform:`translateX(${backwards?-10:10}px)`},{opacity:1,transform:'none'}],{duration:320});
    }
    return {run,cancel};
  }
  const api={createIntro,createMotion};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifyExperience=api;
})(globalThis);
