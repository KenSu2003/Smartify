(function(scope){
  'use strict';
  const duration=420;
  const clamp=n=>Math.max(0,Math.min(1,n));
  function interpolate(from,to,t){const ease=1-Math.pow(1-clamp(t),3);return Object.fromEntries(['x','y','width','height'].map(key=>[key,from[key]+(to[key]-from[key])*ease]));}
  function drawAnchor(ctx,box,opacity){
    if(!box||opacity<=0)return;
    const pad=5,x=box.x-pad,y=box.y-pad,w=box.width+pad*2,h=box.height+pad*2,r=Math.min(10,w/4,h/4);
    ctx.save();ctx.globalAlpha=opacity;ctx.beginPath();
    ctx.moveTo(x+r,y);ctx.lineTo(x+w-r,y);ctx.quadraticCurveTo(x+w,y,x+w,y+r);
    ctx.lineTo(x+w,y+h-r);ctx.quadraticCurveTo(x+w,y+h,x+w-r,y+h);
    ctx.lineTo(x+r,y+h);ctx.quadraticCurveTo(x,y+h,x,y+h-r);
    ctx.lineTo(x,y+r);ctx.quadraticCurveTo(x,y,x+r,y);ctx.closePath();
    ctx.strokeStyle='#14171c';ctx.lineWidth=4;ctx.stroke();ctx.strokeStyle='#dfe8f7';ctx.lineWidth=1.5;ctx.stroke();ctx.restore();
  }
  function create({document:doc=document,now=()=>performance.now(),request=requestAnimationFrame,cancelFrame=cancelAnimationFrame,schedule=setTimeout,unschedule=clearTimeout}={}){
    let active=null;
    function cancel(){
      if(!active)return;const a=active;active=null;cancelFrame(a.frame);unschedule(a.timeout);
      a.image?.removeEventListener('load',a.start);a.image?.removeEventListener('error',cancel);
      a.observer?.disconnect();a.layer.style.opacity='';a.ghost.remove();a.overlay?.remove();
    }
    function capture(stage,layer,region){
      cancel();if(!stage||!layer?.cloneNode)return null;
      const box=stage.getBoundingClientRect(),image=layer.querySelector('img');
      if(!box.width||!box.height||image&&(!image.complete||!image.naturalWidth))return null;
      try{
        const ghost=layer.cloneNode(true),originals=layer.querySelectorAll('canvas');
        ghost.querySelectorAll('canvas').forEach((copy,i)=>{copy.width=originals[i].width;copy.height=originals[i].height;copy.getContext('2d').drawImage(originals[i],0,0);});
        // The frozen layer is presentation-only, never a second set of controls.
        ghost.removeAttribute('id');ghost.querySelectorAll('[id]').forEach(el=>el.removeAttribute('id'));
        ghost.querySelectorAll('[data-action]').forEach(el=>el.removeAttribute('data-action'));
        ghost.inert=true;ghost.setAttribute('aria-hidden','true');ghost.className='sf-comparison-ghost';
        return {ghost,region:region(),width:box.width,height:box.height};
      }catch{return null;}
    }
    function run({snapshot,stage,layer,region,reduced=false}){
      cancel();if(!snapshot||!stage||!layer||reduced||doc.hidden)return;
      const a=active={ghost:snapshot.ghost,layer,frame:0,timeout:0,overlay:null,image:null,start:null,observer:null};
      stage.appendChild(a.ghost);layer.style.opacity='0';
      function tick(time){
        if(active!==a)return;
        if(doc.hidden||!stage.isConnected){cancel();return;}
        const t=clamp((time-a.started)/duration);
        layer.style.opacity=String(1-Math.pow(1-t,3));a.ghost.style.opacity=String(Math.pow(1-t,2));
        if(a.ctx){
          const target=region();a.ctx.clearRect(0,0,a.width,a.height);
          if(target)drawAnchor(a.ctx,interpolate(snapshot.region,target,t),clamp(t/.12)*clamp((1-t)/.28)*.9);
        }
        if(t===1){cancel();return;}a.frame=request(tick);
      }
      a.start=()=>{
        if(active!==a)return;
        unschedule(a.timeout);a.image?.removeEventListener('load',a.start);
        if(a.image&&!a.image.naturalWidth){cancel();return;}
        const box=stage.getBoundingClientRect();a.width=box.width;a.height=box.height;
        if(snapshot.region&&region()){
          try{
            a.overlay=doc.createElement('canvas');a.overlay.className='sf-comparison-anchor';a.overlay.setAttribute('aria-hidden','true');
            const dpr=Math.min(scope.window?.devicePixelRatio||1,2);
            a.overlay.width=Math.round(a.width*dpr);a.overlay.height=Math.round(a.height*dpr);a.ctx=a.overlay.getContext('2d');
            a.ctx?.setTransform(dpr,0,0,dpr,0,0);stage.appendChild(a.overlay);
          }catch{a.ctx=null;}
        }
        a.started=now();a.frame=request(tick);
      };
      if(typeof ResizeObserver==='function'){
        a.observer=new ResizeObserver(()=>{const box=stage.getBoundingClientRect();if(Math.abs(box.width-snapshot.width)>1||Math.abs(box.height-snapshot.height)>1)cancel();});a.observer.observe(stage);
      }
      a.image=layer.querySelector('img');
      if(a.image&&!a.image.complete){
        a.image.addEventListener('load',a.start,{once:true});a.image.addEventListener('error',cancel,{once:true});
        a.timeout=schedule(cancel,1200);
      }else a.start();
    }
    return {capture,run,cancel};
  }
  const api={create,interpolate,drawAnchor};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifyComparison=api;
})(globalThis);
