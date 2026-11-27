(function(scope){
  'use strict';
  // A self-contained, perspective-projected 3D mesh. No model downloads or GPU dependency.
  const TAU=Math.PI*2,defaults={yaw:-.48,pitch:.68,roll:-.23,zoom:1};
  const presets={signature:defaults,front:{yaw:0,pitch:1.14,roll:0,zoom:1.05},side:{yaw:1.2,pitch:.28,roll:-.08,zoom:1.08},inside:{yaw:0,pitch:-.9,roll:.12,zoom:1.05}};
  const clamp=(n,a,b)=>Math.max(a,Math.min(b,n));
  const finite=(n,fallback)=>Number.isFinite(n)?n:fallback;
  const unit=v=>{const length=Math.hypot(...v)||1;return v.map(n=>n/length);};
  const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
  function normalizeView(view={}){
    return {yaw:finite(view.yaw,defaults.yaw)%TAU,pitch:clamp(finite(view.pitch,defaults.pitch),-1.35,1.35),roll:clamp(finite(view.roll,defaults.roll),-.5,.5),zoom:clamp(finite(view.zoom,1),.75,1.5),panX:clamp(finite(view.panX,0),-.5,.5),panY:clamp(finite(view.panY,0),-.5,.5)};
  }
  function rotateView(view,dx,dy){return normalizeView({...view,yaw:view.yaw+dx*.012,pitch:view.pitch+dy*.008});}
  function zoomView(view,factor){return normalizeView({...view,zoom:view.zoom*finite(factor,1)});}
  function samplePulse(segments,elapsed,playing,reduced){
    const total=segments.reduce((a,b)=>a+b,0),done=elapsed>=total;
    let segment=0,end=segments[0];
    while(elapsed>=end&&segment<segments.length-1){segment++;end+=segments[segment];}
    const tapping=playing&&!done&&segment%2===0;
    return {segment,tapping,progress:clamp(elapsed/total,0,1),wave:tapping&&!reduced?(elapsed-end+segments[segment])/segments[segment]:null,phase:done?'Complete':playing?(tapping?'Tap':'Pause'):'Ready',offset:tapping&&!reduced?Math.sin(elapsed*.045)*.018:0};
  }
  const materials={
    strap:{color:[.20,.215,.24],metal:.12},
    case:{color:[.28,.30,.33],metal:.45},
    silver:{color:[.76,.79,.84],metal:.85},
    top:{color:[.17,.185,.21],metal:.48},
    inlay:{color:[.82,.85,.90],metal:.7}
  };
  materials.pcb={color:[.10,.28,.39],metal:.12};
  materials.chip={color:[.10,.13,.17],metal:.2};
  materials.foil={color:[.53,.57,.64],metal:.6};
  materials.solder={color:[.62,.66,.70],metal:.7};
  materials.connector={color:[.79,.80,.77],metal:.06};
  materials.tape={color:[.56,.43,.18],metal:.12};
  materials.label={color:[.71,.74,.76],metal:.02};
  const partOffsets={shell:[.05,.95,-.4],controller:[-.82,.65,0],driver:[.75,.55,-.15],motor:[1.1,-.6,.25],battery:[-1.15,-.4,.25],power:[0,-.55,1.05],strap:[0,0,0]};
  // Nano header order follows Arduino ABX00027; the other breakout pad positions
  // are visual anchors, NOT a verified physical pinout. See the source notes.
  const terminals={
    controller:{SDA:[0,1.12,.186],SCL:[-.48/7,1.12,.186],GND:[-.48*6/7,1.12,.186],supply:[-.48,1.12,.186],return:[-.48*4/7,1.12,-.186]},
    driver:{SDA:[-.102,1.12,.205],SCL:[-.034,1.12,.205],GND:[.034,1.12,.205],a:[-.08,1.08,-.22],b:[.08,1.08,-.22]},
    battery:{a:[.44,1.08,-.07],b:[.44,1.08,.07]},
    power:{a:[-.29,1.18,-.06],b:[-.29,1.18,.06],supply:[.26,1.10,.21],return:[.16,1.10,.21]},
    motor:{a:[-.12,1.05,-.065],b:[-.12,1.05,.065]}
  };
  const wireSpecs=[
    ['control','controller','SDA','driver','SDA','SDA','#85aeb7',true,.35],
    ['control','controller','SCL','driver','SCL','SCL','#9dadd2',true,.43],
    ['control','controller','GND','driver','GND','GND','#a0a4ac',true,.27],
    ['battery','battery','a','power','a','Battery lead','#a86b73',false,.20],
    ['battery','battery','b','power','b','Battery return','#7f899a',false,.25],
    ['supply','power','supply','controller','supply','Supply','#a86b73',false,.15],
    ['supply','power','return','controller','return','Supply return','#7f899a',false,.23],
    ['drive','driver','a','motor','a','Motor lead','#a86b73',false,.20],
    ['drive','driver','b','motor','b','Motor return','#839dbe',false,.28]
  ];
  let cachedMesh;
  function buildMesh(){
    if(cachedMesh)return cachedMesh;
    const faces=[];
    const face=(points,normal,material,part='shell')=>faces.push({points,normal:unit(normal),material,part});
    const rx=.88,ry=1.08;
    const superEllipse=(angle,radius)=>radius*Math.sign(Math.cos(angle))*Math.sqrt(Math.abs(Math.cos(angle)));
    function bandPoint(t,p,extra=0){
      const outward=unit([Math.cos(t)/rx,Math.sin(t)/ry,0]);
      const r=superEllipse(p,.065+extra),z=superEllipse(p-Math.PI/2,.35+extra);
      return [rx*Math.cos(t)+outward[0]*r,ry*Math.sin(t)+outward[1]*r,z];
    }
    function bandNormal(t,p){
      const outward=unit([Math.cos(t)/rx,Math.sin(t)/ry,0]);
      const nr=Math.sign(Math.cos(p))*Math.pow(Math.abs(Math.cos(p)),1.5)/.065;
      const nz=Math.sign(Math.sin(p))*Math.pow(Math.abs(Math.sin(p)),1.5)/.35;
      return unit([outward[0]*nr,outward[1]*nr,nz]);
    }
    for(let i=0;i<112;i++)for(let j=0;j<16;j++){
      const t=i*TAU/112,t2=(i+1)*TAU/112,p=j*TAU/16,p2=(j+1)*TAU/16;
      if((t+t2)/2>1.04&&(t+t2)/2<2.10)continue;
      face([bandPoint(t,p),bandPoint(t2,p),bandPoint(t2,p2),bandPoint(t,p2)],bandNormal((t+t2)/2,(p+p2)/2),'strap','strap');
    }
    // Rounded, beveled enclosure following the top of the band. It has no invented display or buttons.
    function outline(width,depth,radius,y){
      const points=[];
      for(let c=0;c<4;c++){
        const a=c*Math.PI/2,cx=(c===0||c===3?1:-1)*(width/2-radius),cz=(c<2?1:-1)*(depth/2-radius);
        for(let i=0;i<=10;i++){
          const angle=a+i*Math.PI/20;
          points.push([cx+radius*Math.cos(angle),y,cz+radius*Math.sin(angle)]);
        }
      }
      return points;
    }
    function enclosure(width,depth,radius,levels,material,part='shell',at=[0,0,0]){
      const start=faces.length;
      const loops=levels.map(([y,inset])=>outline(width-inset*2,depth-inset*2,Math.max(.025,radius-inset),y));
      for(let k=0;k<loops.length-1;k++){
        const bottom=loops[k],top=loops[k+1],dy=levels[k+1][0]-levels[k][0],dr=levels[k+1][1]-levels[k][1];
        for(let i=0;i<bottom.length;i++){
          const j=(i+1)%bottom.length,a=bottom[i],b=bottom[j],edge=[b[0]-a[0],0,b[2]-a[2]];
          const outward=unit([edge[2],0,-edge[0]]);
          face([a,b,top[j],top[i]],[outward[0]*dy,dr,outward[2]*dy],material,part);
        }
      }
      face(loops[0].slice().reverse(),[0,-1,0],material,part);
      face(loops.at(-1),[0,1,0],material,part);
      for(let i=start;i<faces.length;i++)faces[i].points=faces[i].points.map(p=>p.map((n,j)=>n+at[j]));
    }
    enclosure(1.18,.83,.23,[[.91,.06],[.98,0],[1.16,0],[1.205,.025]],'case');
    enclosure(1.17,.82,.225,[[1.18,0],[1.22,.018]],'silver');
    enclosure(1.12,.77,.205,[[1.215,0],[1.245,.03]],'top');
    // Small brushed-silver inlay is decoration, never a status light.
    enclosure(.28,.035,.017,[[1.247,0],[1.251,.002]],'inlay');
    function box(x,y,z,w,h,d,material,part){
      const p=[[-1,-1,-1],[1,-1,-1],[1,-1,1],[-1,-1,1],[-1,1,-1],[1,1,-1],[1,1,1],[-1,1,1]].map(v=>[x+v[0]*w/2,y+v[1]*h/2,z+v[2]*d/2]);
      for(const [indices,n] of [[[0,3,2,1],[0,-1,0]],[[4,5,6,7],[0,1,0]],[[0,1,5,4],[0,0,-1]],[[1,2,6,5],[1,0,0]],[[2,3,7,6],[0,0,1]],[[3,0,4,7],[-1,0,0]]])face(indices.map(i=>p[i]),n,material,part);
    }
    function disc(x,y,z,r,material,part){face(Array.from({length:12},(_,i)=>[x+r*Math.cos(i*TAU/12),y,z+r*Math.sin(i*TAU/12)]),[0,1,0],material,part);}
    function pad(x,y,z,part,r=.022){disc(x,y,z,r,'solder',part);disc(x,y+.001,z,r*.48,'chip',part);}
    function smd(x,y,z,w,d,part){box(x,y,z,w,.022,d,'chip',part);for(const a of [-1,1])box(x+a*w*.45,y,z,w*.16,.025,d,'solder',part);}
    function usb(x,y,z,part,side=-1){box(x,y,z,.17,.10,.19,'silver',part);box(x+side*.086,y,z,.003,.058,.142,'chip',part);box(x+side*.088,y-.012,z,.004,.012,.10,'connector',part);}
    // Source-informed visual models. The October 14 hardware is breadboard-mounted;
    // the exploded arrangement and all non-Nano dimensions remain illustrative.
    enclosure(1.12,.448,.035,[[1.015,0],[1.055,0]],'pcb','controller');
    for(const z of [-.186,.186]){
      box(0,.995,z,1.02,.065,.060,'chip','controller');
      for(let i=0;i<15;i++){const x=-.48+i*.48/7;pad(x,1.056,z,'controller');box(x,1.015,z,.014,.21,.014,'silver','controller');}
    }
    enclosure(.32,.29,.022,[[1.056,0],[1.145,.012]],'silver','controller',[.29,0,0]);
    box(.29,1.147,0,.26,.002,.23,'foil','controller');
    box(-.15,1.081,0,.19,.05,.19,'chip','controller');
    for(let i=0;i<6;i++)for(const z of [-.105,.105])box(-.23+i*.031,1.065,z,.012,.016,.035,'solder','controller');
    usb(-.51,1.10,0,'controller');
    box(.06,1.075,-.08,.07,.035,.06,'silver','controller');
    for(const [x,z] of [[-.32,-.1],[-.32,.07],[.04,.07],[.47,.02],[.48,-.10]])smd(x,1.067,z,.05,.026,'controller');
    enclosure(.52,.50,.035,[[1.025,0],[1.065,0]],'pcb','driver');
    for(const x of [-.20,.20])for(const z of [-.19,.14])pad(x,1.066,z,'driver',.031);
    box(0,1.087,-.025,.12,.044,.13,'chip','driver');
    for(const x of [-.08,.08])for(let i=0;i<4;i++)box(x,1.074,-.07+i*.03,.035,.013,.014,'solder','driver');
    box(0,1.018,.205,.41,.07,.065,'chip','driver');
    for(let i=0;i<6;i++){const x=-.17+i*.068;pad(x,1.066,.205,'driver');box(x,1.04,.205,.014,.16,.014,'silver','driver');}
    for(const x of [-.08,.08])pad(x,1.08,-.22,'driver',.028);
    smd(-.16,1.08,-.04,.06,.035,'driver');smd(.15,1.08,-.04,.06,.035,'driver');
    // Silver pouch, crimped perimeter, yellow protective tape and a quiet label.
    enclosure(.98,.68,.045,[[1.005,0],[1.025,0]],'foil','battery');
    enclosure(.89,.59,.055,[[1.025,0],[1.13,.025]],'silver','battery');
    box(.43,1.08,0,.065,.11,.60,'tape','battery');box(-.43,1.08,0,.045,.11,.60,'tape','battery');
    box(-.02,1.133,0,.65,.003,.41,'label','battery');
    for(let i=0;i<4;i++)box(-.05,1.136,-.11+i*.065,i===0?.43:.34,.002,i===0?.026:.012,'foil','battery');
    // Match the observed connector/USB/inductor silhouette without naming the module.
    enclosure(.72,.51,.035,[[1.02,0],[1.065,0]],'pcb','power');
    box(-.26,1.125,0,.20,.12,.20,'connector','power');box(-.26,1.187,0,.12,.002,.12,'chip','power');
    usb(.30,1.11,-.10,'power',1);
    box(.04,1.12,0,.19,.11,.18,'chip','power');box(.04,1.178,0,.14,.005,.13,'foil','power');
    smd(-.09,1.085,-.15,.08,.045,'power');smd(.16,1.085,.10,.09,.055,'power');
    for(const x of [.16,.26])pad(x,1.10,.21,'power');
    // The team video shows a coin-style motor and two leads; its part number is unknown.
    const motorLoops=[1.015,1.075].map(y=>Array.from({length:40},(_,i)=>[.155*Math.cos(i*TAU/40),y,.155*Math.sin(i*TAU/40)]));
    for(let i=0;i<40;i++){const j=(i+1)%40,t=(i+.5)*TAU/40;face([motorLoops[0][i],motorLoops[0][j],motorLoops[1][j],motorLoops[1][i]],[Math.cos(t),0,Math.sin(t)],'silver','motor');}
    face(motorLoops[0].slice().reverse(),[0,-1,0],'silver','motor');face(motorLoops[1],[0,1,0],'silver','motor');
    disc(0,1.077,0,.132,'foil','motor');box(-.13,1.045,0,.045,.05,.14,'chip','motor');
    for(const z of [-.065,.065])pad(-.12,1.05,z,'motor',.015);
    cachedMesh=faces;return faces;
  }
  function rotation(view){
    const cx=Math.cos(view.pitch),sx=Math.sin(view.pitch),cy=Math.cos(view.yaw),sy=Math.sin(view.yaw),cz=Math.cos(view.roll),sz=Math.sin(view.roll);
    return p=>{const y=p[1]*cx-p[2]*sx,z=p[1]*sx+p[2]*cx,x=p[0]*cy+z*sy,z2=-p[0]*sy+z*cy;return [x*cz-y*sz,x*sz+y*cz,z2];};
  }
  const key=unit([-3,5,5]),fill=unit([4,1,2]),rim=unit([1,2,-3]),half=unit([key[0],key[1],key[2]+1]);
  const tones={morning:[.98,.99,1],day:[.95,.98,1],dusk:[.96,.96,1],night:[.90,.95,1]};
  function shade(normal,material,scene){
    const m=materials[material],tone=tones[scene]||tones.night;
    const light=.32+.53*Math.max(0,dot(normal,key))+.22*Math.max(0,dot(normal,fill));
    const spec=Math.pow(Math.max(0,dot(normal,half)),m.metal>.6?34:22)*(.12+.48*m.metal);
    const edge=Math.pow(1-Math.abs(normal[2]),3)*(.07+.14*m.metal);
    const back=Math.pow(Math.max(0,dot(normal,rim)),4)*.13;
    return m.color.map((c,i)=>Math.round(clamp(c*light+spec*tone[i]+edge*[.93,.94,.96][i]+back*tone[i],0,1)*255));
  }
  function worldPoint(part,p,explosion,offset=0){return p.map((n,i)=>n+partOffsets[part][i]*explosion+(i===0&&part==='motor'&&explosion>0?offset*2:0));}
  function projection(width,height,view,explosion,offset=0){
    const rotate=rotation(view),scale=Math.min(width*.43,height*.36)*view.zoom/(1+explosion*.60);
    return point=>{const p=rotate(point),perspective=5/(5-p[2]);return [width*(.5+(view.panX||0))+(p[0]+(explosion>0?0:offset))*scale*perspective,height*(.52+explosion*.10+(view.panY||0))-p[1]*scale*perspective,p[2]];};
  }
  function projectWires(width,height,view,options={}){
    const explosion=clamp(finite(options.explosion,0),0,1);
    if(!options.annotations||explosion<.6)return [];
    const project=projection(width,height,view,explosion),active=options.annotations.activeLinks(options.selected),reveal=clamp((explosion-.6)/.4,0,1);
    return wireSpecs.map(([link,from,start,to,end,signal,color,documented,lift])=>{
      const a=worldPoint(from,terminals[from][start],explosion,options.offset),b=worldPoint(to,terminals[to][end],explosion,options.offset);
      const c=a.map((n,i)=>n+(i===1?lift:i===2?.16:0)),d=b.map((n,i)=>n+(i===1?lift:i===2?.16:0));
      const selected=active.includes(link),opacity=reveal*(selected?1:1-clamp(options.attention||0,0,1));
      const points=Array.from({length:25},(_,i)=>{const t=i/24,u=1-t;return project(a.map((n,j)=>u*u*u*n+3*u*u*t*c[j]+3*u*t*t*d[j]+t*t*t*b[j]));});
      return {link,from,to,signal,color,documented,selected,opacity,points};
    });
  }
  function projectMesh(width,height,view,options={}){
    const explosion=clamp(finite(options.explosion,0),0,1),offset=options.offset||0;
    const rotate=rotation(view),project=projection(width,height,view,explosion,offset);
    const prepared=[];
    for(const f of buildMesh()){
      if(explosion<.01&&!['shell','strap'].includes(f.part))continue;
      const world=f.points.map(p=>worldPoint(f.part,p,explosion,offset)),points=world.map(rotate),normal=rotate(f.normal);
      const center=points.reduce((sum,p)=>sum.map((n,i)=>n+p[i]/points.length),[0,0,0]);
      if(dot(normal,[-center[0],-center[1],5-center[2]])<=0)continue;
      const projected=world.map(p=>project(p).slice(0,2));
      prepared.push({points:projected,z:center[2],normal,material:f.material,part:f.part});
    }
    prepared.sort((a,b)=>a.z-b.z);
    return prepared;
  }
  function hitTest(width,height,view,x,y,options={}){
    const faces=projectMesh(width,height,view,options);
    for(let k=faces.length-1;k>=0;k--){
      const points=faces[k].points;let inside=false;
      for(let i=0,j=points.length-1;i<points.length;j=i++){
        const a=points[i],b=points[j];
        if((a[1]>y)!==(b[1]>y)&&x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0])inside=!inside;
      }
      if(inside)return faces[k].part;
    }
    return null;
  }
  function partBounds(faces){
    const bounds={};
    for(const face of faces)for(const [x,y] of face.points){const b=bounds[face.part]||(bounds[face.part]={left:Infinity,right:-Infinity,top:Infinity,bottom:-Infinity});b.left=Math.min(b.left,x);b.right=Math.max(b.right,x);b.top=Math.min(b.top,y);b.bottom=Math.max(b.bottom,y);}
    return bounds;
  }
  const overlap=(a,b)=>Math.max(0,Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x))*Math.max(0,Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y));
  function layoutAnnotations(ctx,width,height,view,options={},faces){
    if(!options.annotations||options.explosion<.6)return [];
    const bounds=partBounds(faces||projectMesh(width,height,view,options)),fontSize=options.fontSize||13,labels=[];
    ctx.font=`${fontSize}px Helvetica`;
    for(const part of ['shell','controller','driver','battery','motor','power','strap']){
      const b=bounds[part];if(!b)continue;
      const text=part==='driver'?'Driver':options.annotations.parts[part].short;
      const w=Math.max(44,Math.ceil(ctx.measureText(text).width)+16),h=44,anchor=[(b.left+b.right)/2,part==='strap'?b.bottom-8:(b.top+b.bottom)/2];
      const candidates=[[anchor[0]-w/2,b.bottom+2],[anchor[0]-w/2,b.top-h-2],[b.right+4,anchor[1]-h/2],[b.left-w-4,anchor[1]-h/2]];
      // Nearby callouts first; a bounded grid resolves crowded/rotated views without shrinking text.
      for(let y=4;y<=height-h-4;y+=14)for(let x=4;x<=width-w-4;x+=14)candidates.push([x,y]);
      let best=null,bestScore=Infinity;
      for(const [x,y] of candidates){
        const rect={x:clamp(x,4,width-w-4),y:clamp(y,4,height-h-4),w,h};
        if(labels.some(label=>overlap(rect,label.rect)>0))continue;
        const cx=rect.x+w/2,cy=rect.y+h/2;
        let score=Math.hypot(cx-anchor[0],cy-anchor[1]);
        // Keep names off the small electronics; the open space inside the strap may hold a callout.
        for(const [key,box] of Object.entries(bounds))if(key!=='strap')score+=overlap({x:rect.x,y:rect.y+10,w,h:24},{x:box.left-3,y:box.top-3,w:box.right-box.left+6,h:box.bottom-box.top+6})*.22;
        if(score<bestScore){bestScore=score;best=rect;}
      }
      if(best)labels.push({part,text,anchor,rect:best,opacity:part===options.selected?1:1-clamp(options.attention||0,0,1)});
    }
    return labels;
  }
  function drawWireSegment(ctx,segment){
    const {wire,a,b,distance}=segment;
    ctx.save();ctx.globalAlpha=wire.opacity*(wire.selected?1:.48);ctx.lineCap='round';
    ctx.setLineDash(wire.documented?[]:[4,3]);ctx.lineDashOffset=-distance;
    ctx.beginPath();ctx.moveTo(a[0],a[1]);ctx.lineTo(b[0],b[1]);
    ctx.strokeStyle='#10141b';ctx.lineWidth=wire.selected?3:2.3;ctx.stroke();
    ctx.strokeStyle=wire.color;ctx.lineWidth=wire.selected?1.9:1.25;ctx.stroke();
    ctx.restore();
  }
  function drawLabels(ctx,labels,options){
    ctx.save();const reveal=clamp((options.explosion-.6)/.4,0,1);ctx.font=`${options.fontSize||13}px Helvetica`;ctx.textAlign='center';ctx.textBaseline='middle';
    for(const label of labels){
      ctx.globalAlpha=reveal*label.opacity;if(ctx.globalAlpha===0)continue;
      const {rect:r,anchor:a}=label,selected=label.part===options.selected,cx=r.x+r.w/2,cy=r.y+r.h/2;
      const end=[clamp(a[0],r.x+5,r.x+r.w-5),clamp(a[1],cy-11,cy+11)];
      ctx.beginPath();ctx.moveTo(...a);ctx.lineTo(...end);ctx.strokeStyle=selected?'#dfe8f7':'#7e899b';ctx.lineWidth=selected?1:.65;ctx.stroke();
      ctx.fillStyle='#0e1117';ctx.fillRect(r.x,cy-11,r.w,22);
      ctx.fillStyle=selected?'#f0f3fa':'#b7bfcd';ctx.fillText(label.text,cx,cy);
      if(selected){ctx.beginPath();ctx.moveTo(r.x+8,cy+12);ctx.lineTo(r.x+r.w-8,cy+12);ctx.strokeStyle='#dfe8f7';ctx.lineWidth=1.5;ctx.stroke();}
    }
    ctx.restore();
  }
  function renderFrame(ctx,width,height,view=normalizeView(),options={}){
    ctx.clearRect(0,0,width,height);
    const wave=options.wave;
    if(Number.isFinite(wave)&&!options.explosion){
      const p=rotation(view)([0,.85,0]),scale=Math.min(width*.43,height*.36)*view.zoom,depth=5/(5-p[2]);
      const x=width/2+p[0]*scale*depth,y=height*.52-p[1]*scale*depth;
      for(let i=0;i<2;i++){
        const progress=clamp(wave-i*.22,0,1);if(!progress)continue;
        const radius=(.25+progress*.74)*scale;
        ctx.beginPath();ctx.ellipse(x,y,radius,radius*.58,-view.roll,0,TAU);
        ctx.strokeStyle=`rgba(221,232,250,${(1-progress)*.4})`;ctx.lineWidth=1.4;ctx.stroke();
      }
    }
    const prepared=projectMesh(width,height,view,options);
    const labels=layoutAnnotations(ctx,width,height,view,options,prepared);
    // Short wire segments share the mesh depth order, so cables go behind boards
    // and rise out of their actual model terminals as the camera turns.
    for(const wire of projectWires(width,height,view,options)){
      if(!wire.opacity)continue;let distance=0;
      for(let i=1;i<wire.points.length;i++){
        const a=wire.points[i-1],b=wire.points[i];prepared.push({wire,a,b,distance,z:(a[2]+b[2])/2});distance+=Math.hypot(b[0]-a[0],b[1]-a[1]);
      }
    }
    prepared.sort((a,b)=>a.z-b.z);
    ctx.lineJoin='round';ctx.lineWidth=.65;
    for(const face of prepared){
      if(face.wire){drawWireSegment(ctx,face);continue;}
      ctx.beginPath();face.points.forEach((p,i)=>i?ctx.lineTo(...p):ctx.moveTo(...p));ctx.closePath();
      let color=shade(face.normal,face.material,options.scene);
      if(options.explosion&&options.selected)color=color.map((n,i)=>Math.round(face.part===options.selected?n*.75+[219,231,250][i]*.25:n*.77*(1-.35*clamp(options.attention||0,0,1))));
      ctx.fillStyle=ctx.strokeStyle=`rgb(${color.join(',')})`;ctx.fill();ctx.stroke();
    }
    if(labels.length)drawLabels(ctx,labels,options);
    return labels;
  }
  function mount(canvas,{interactive=false,view,scene='night',explosion:initialExplosion=0,annotations=null,fontSize=13,reducedMotion=false,onChange=()=>{},onTap=()=>{},onInteraction=()=>{},onMotionChange=()=>{},onFocusChange=()=>{}}={}){
    const ctx=canvas.getContext('2d',{alpha:true});
    if(!ctx)return null;
    let camera=normalizeView(view),light=scene,offset=0,wave=null,frame=0,disposed=false,suspended=false,width=0,height=0,lastDraw=0,lastFrame=0;
    let velocity={x:0,y:0},transition=null,auto=false,reduced=!!reducedMotion,gesture=null;
    let explosion=clamp(finite(initialExplosion,0),0,1),explodeTransition=null,selected=null;
    let labels=[];
    let overview=null,focused=null,attention=0,attentionTransition=null;
    const pointers=new Map(),events=[];
    function draw(now=0){
      frame=0;if(disposed||suspended||!canvas.isConnected||document.hidden){halt();return;}
      const dt=clamp(now-lastFrame,0,48);lastFrame=now;let moved=false;
      if(attentionTransition){const t=clamp((now-attentionTransition.start)/340,0,1);attention=attentionTransition.from+(attentionTransition.to-attentionTransition.from)*(1-Math.pow(1-t,4));if(t===1){attention=attentionTransition.to;attentionTransition=null;}}
      if(explodeTransition){const t=clamp((now-explodeTransition.start)/520,0,1);explosion=explodeTransition.from+(explodeTransition.to-explodeTransition.from)*(1-Math.pow(1-t,4));if(t===1){explosion=explodeTransition.to;explodeTransition=null;}}
      if(transition){
        const t=clamp((now-transition.start)/(transition.duration||460),0,1),ease=1-Math.pow(1-t,4),from=transition.from,to=transition.to;
        const yaw=((to.yaw-from.yaw+Math.PI)%TAU+TAU)%TAU-Math.PI;
        camera=normalizeView({yaw:from.yaw+yaw*ease,pitch:from.pitch+(to.pitch-from.pitch)*ease,roll:from.roll+(to.roll-from.roll)*ease,zoom:from.zoom+(to.zoom-from.zoom)*ease,panX:from.panX+(to.panX-from.panX)*ease,panY:from.panY+(to.panY-from.panY)*ease});
        if(t===1){camera=to;if(transition.kind==='restore')overview=null;transition=null;}moved=true;
      }else if(!pointers.size&&(auto||velocity.x||velocity.y)){
        const decay=Math.exp(-dt/125);
        camera=rotateView(camera,auto?dt*.025:velocity.x*125*(1-decay),auto?0:velocity.y*125*(1-decay));
        velocity={x:velocity.x*decay,y:velocity.y*decay};
        if(Math.hypot(velocity.x,velocity.y)<.012)velocity={x:0,y:0};moved=true;
      }
      if(moved)onChange({...camera});
      const box=canvas.getBoundingClientRect();width=canvas.clientWidth||box.width;height=canvas.clientHeight||box.height;if(!width||!height)return;
      const dpr=Math.min(window.devicePixelRatio||1,2),w=Math.round(width*dpr),h=Math.round(height*dpr);
      if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h;}
      ctx.setTransform(dpr,0,0,dpr,0,0);labels=renderFrame(ctx,width,height,camera,{scene:light,offset,wave,explosion,selected,annotations,fontSize,attention});lastDraw=now;
      canvas.dataset.ready='true';
      if(transition||attentionTransition||explodeTransition||auto||velocity.x||velocity.y)request();
    }
    function request(){if(!frame&&!disposed&&!suspended)frame=requestAnimationFrame(draw);}
    function notify(){onChange({...camera});request();}
    function halt(){velocity={x:0,y:0};transition=null;if(auto){auto=false;onMotionChange(false);}}
    function interrupt(){halt();lastFrame=performance.now();}
    function moveAttention(to,value,kind){
      interrupt();const now=performance.now();
      if(reduced){camera=to;attention=value;attentionTransition=null;if(kind==='restore')overview=null;notify();}
      else{transition={from:{...camera},to,start:now,duration:340,kind};attentionTransition={from:attention,to:value,start:now};request();}
    }
    function focusPart(part){
      if(!annotations?.parts[part])return;
      if(!overview)overview={...camera};
      const to=normalizeView({...camera,zoom:overview.zoom*1.14,panX:0,panY:0});
      const related=new Set([part]);for(const link of annotations.links)if(link.from===part||link.to===part){related.add(link.from);related.add(link.to);}
      let bounds=partBounds(projectMesh(width,height,to,{explosion:1}));if(!bounds[part])return;
      const extent=()=>{const boxes=[...related].map(key=>bounds[key]).filter(Boolean);return {left:Math.min(...boxes.map(b=>b.left)),right:Math.max(...boxes.map(b=>b.right)),top:Math.min(...boxes.map(b=>b.top)),bottom:Math.max(...boxes.map(b=>b.bottom))};};
      let group=extent();const fit=Math.min(1,(width-28)/(group.right-group.left),(height-28)/(group.bottom-group.top));
      if(fit<1){to.zoom=Math.max(.75,to.zoom*fit);bounds=partBounds(projectMesh(width,height,to,{explosion:1}));group=extent();}
      const b=bounds[part];
      to.panX=clamp((width*.5-(b.left+b.right)/2)*.68,14-group.left,width-14-group.right)/width;
      to.panY=clamp((height*.46-(b.top+b.bottom)/2)*.68,14-group.top,height-14-group.bottom)/height;
      focused=selected=part;moveAttention(normalizeView(to),1,'part');onFocusChange(part);
    }
    function clearFocus(immediate=false){
      if(!overview)return;const to={...overview};focused=null;
      if(immediate){interrupt();camera=to;overview=null;attention=0;attentionTransition=null;notify();}
      else moveAttention(to,0,'restore');
      onFocusChange(null);
    }
    function settleFocus(){
      if(transition?.kind){camera=transition.to;if(transition.kind==='restore')overview=null;transition=null;onChange({...camera});}
      if(attentionTransition){attention=attentionTransition.to;attentionTransition=null;}
    }
    function on(name,listener,options){canvas.addEventListener(name,listener,options);events.push([name,listener,options]);}
    const position=e=>({x:e.clientX,y:e.clientY});
    const distance=()=>{const p=[...pointers.values()];return p.length===2?Math.hypot(p[0].x-p[1].x,p[0].y-p[1].y):0;};
    if(interactive){
      on('pointerdown',e=>{
        if(e.pointerType==='mouse'&&e.button!==0||pointers.size>=2)return;
        interrupt();
        if(!pointers.size)gesture={start:position(e),last:performance.now(),moved:false,multi:false};
        else gesture.multi=true;
        pointers.set(e.pointerId,position(e));try{canvas.setPointerCapture(e.pointerId);}catch{}canvas.classList.add('sf-dragging');
      });
      on('pointermove',e=>{
        if(!pointers.has(e.pointerId))return;
        const before=distance(),previous=pointers.get(e.pointerId);pointers.set(e.pointerId,position(e));
        const now=performance.now(),dt=Math.max(8,now-gesture.last),dx=e.clientX-previous.x,dy=e.clientY-previous.y;
        if(pointers.size===2&&before>0){camera=zoomView(camera,distance()/before);velocity={x:0,y:0};onInteraction('zoom');}
        else{
          if(!gesture.moved&&Math.hypot(e.clientX-gesture.start.x,e.clientY-gesture.start.y)<6)return;
          if(!gesture.moved)onInteraction('rotate');gesture.moved=true;
          camera=rotateView(camera,dx,dy);velocity=reduced?{x:0,y:0}:{x:clamp(dx/dt,-1.6,1.6),y:clamp(dy/dt,-1.1,1.1)};
        }
        gesture.last=now;
        notify();
      });
      const release=e=>{
        if(!pointers.has(e.pointerId))return;pointers.delete(e.pointerId);
        const cancelled=e.type&&e.type!=='pointerup';
        if(cancelled||gesture.multi||performance.now()-gesture.last>90)velocity={x:0,y:0};
        if(!pointers.size){
          canvas.classList.remove('sf-dragging');
          if(!cancelled&&!gesture.multi&&!gesture.moved){
            const box=canvas.getBoundingClientRect(),x=(e.clientX-(box.left||0))*width/box.width,y=(e.clientY-(box.top||0))*height/box.height;
            const label=labels.find(({rect:r,opacity})=>opacity>.2&&x>=r.x&&x<=r.x+r.w&&y>=r.y&&y<=r.y+r.h);
            const part=label?.part||hitTest(width,height,camera,x,y,{explosion});if(part)onTap(part);else if(annotations)clearFocus();
          }
          gesture=null;lastFrame=performance.now();request();
        }
      };
      for(const name of ['pointerup','pointercancel','lostpointercapture'])on(name,release);
      on('wheel',e=>{e.preventDefault();interrupt();onInteraction('zoom');camera=zoomView(camera,Math.exp(-e.deltaY*.001));notify();},{passive:false});
    }
    const observer=typeof ResizeObserver==='function'?new ResizeObserver(request):null;observer?.observe(canvas);
    draw();request();
    return {
      view:()=>({...camera}),
      overviewView:()=>({...overview||camera}),
      focusPart,clearFocus,focusedPart:()=>focused,
      partRegion(part){const b=partBounds(projectMesh(width,height,camera,{explosion}))[part];return b?{x:b.left,y:b.top,width:b.right-b.left,height:b.bottom-b.top}:null;},
      rotate(dx,dy=0){interrupt();onInteraction('rotate');camera=rotateView(camera,dx,dy);notify();},
      zoom(factor){interrupt();onInteraction('zoom');camera=zoomView(camera,factor);notify();},
      reset(){clearFocus(true);interrupt();camera=normalizeView();notify();},
      focus(name){
        if(!presets[name])return;clearFocus(true);interrupt();const to=normalizeView(presets[name]);
        if(reduced){camera=to;notify();}else{transition={from:{...camera},to,start:performance.now()};request();}
      },
      setAutoRotate(value){interrupt();auto=!!value&&!reduced;onMotionChange(auto);if(auto){onInteraction('rotate');request();}},
      isAutoRotating:()=>auto,
      setExploded(value){const to=value?1:0;if(reduced||to===explosion){explosion=to;explodeTransition=null;}else explodeTransition={from:explosion,to,start:performance.now()};request();},
      getExplosion:()=>explosion,
      selectPart(value){selected=partOffsets[value]?value:null;request();},
      setReducedMotion(value){reduced=!!value;if(reduced){settleFocus();halt();if(explodeTransition)explosion=explodeTransition.to;explodeTransition=null;wave=null;offset=0;request();}},
      scene(value){if(light!==value){light=value;request();}},
      pulse(value,sample={}){const nextWave=reduced?null:sample.wave??null;if(value===offset&&nextWave===wave)return;offset=value;wave=nextWave;const now=performance.now();if(!value||now-lastDraw>=32)request();},
      redraw(){suspended=false;lastFrame=performance.now();request();},
      suspend(){suspended=true;settleFocus();halt();if(explodeTransition)explosion=explodeTransition.to;explodeTransition=null;cancelAnimationFrame(frame);frame=0;pointers.clear();gesture=null;canvas.classList.remove('sf-dragging');},
      dispose(){disposed=true;halt();cancelAnimationFrame(frame);observer?.disconnect();for(const event of events)canvas.removeEventListener(...event);pointers.clear();}
    };
  }
  const api={presets,normalizeView,rotateView,zoomView,samplePulse,buildMesh,hitTest,layoutAnnotations,projectWires,renderFrame,mount};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifyBracelet=api;
})(globalThis);
