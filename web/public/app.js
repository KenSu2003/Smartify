(function(){
  'use strict';
  const root=document.getElementById('smartify-iphone-demo');
  if(!root||root.dataset.mounted)return;root.dataset.mounted='true';
  const C=globalThis.SmartifyDemoCore,A=globalThis.SmartifyAppearance,B=globalThis.SmartifyBracelet,H=globalThis.SmartifyHardware,P=globalThis.SmartifyPrototype,E=globalThis.SmartifyExperience,content=root.querySelector('.sf-content'),screen=root.querySelector('.sf-screen'),modalHost=root.querySelector('.sf-modal-host');
  const storageKey='smartify-shared-demo-v1';
  let stored=null;try{stored=JSON.parse(localStorage.getItem(storageKey)||'null');}catch{}
  const restoreSettings=raw=>({reducedMotion:!!raw?.reducedMotion,largeText:!!raw?.largeText,nextFailure:!!raw?.nextFailure,wallpaper:A.normalizeMode(raw?.wallpaper),welcomeSeen:!!raw?.welcomeSeen});
  let state=C.restore(stored?.state),settings=restoreSettings(stored?.settings);
  const S=globalThis.SmartifySession;
  let session=S.restore(stored?.session),rulesTimer=0,sessionGeneration=0;
  let simulatedBracelet=stored?.bracelet?C.restore({version:1,saved:stored.bracelet}).saved:{...state.saved};
  let details=false,modal=null,saveMessage='Saving to bracelet…',play={status:'idle',elapsed:0,started:0,raf:0};
  const motionPreference=window.matchMedia('(prefers-reduced-motion: reduce)');
  let wallpaperVisible=true;
  let bracelet=null,explorerView=B.normalizeView(),explorerAngle='signature';
  let insideView='model',comparisonFocus=null;
  let exploreMode='bracelet',selectedPart='controller',explosionView=0,wiringOpen=false,trace={running:false,raf:0,started:0,step:-1};
  const motion=E.createMotion(),comparison=globalThis.SmartifyComparison.create();
  let welcomeVisible=true,welcomePickerDraft=null,intro=null,renderedRoute=null,transaction=0,toastTimer=0,demoToolsOpen=false,viewControlsOpen=false;
  const icon=(name)=>`<span class="sf-icon" aria-hidden="true"><i data-lucide="${name}"></i></span>`;
  const action=(name,label,cls='',extra='')=>`<button type="button" class="cursor-interaction ${cls}" data-action="${name}" ${extra}>${label}</button>`;
  const pad=n=>String(n).padStart(2,'0');
  const timeParts=minute=>({hour:Math.floor(minute/60)%12||12,minute:pad(minute%60),period:minute<720?'AM':'PM'});
  const timeText=minute=>{const t=timeParts(minute);return `${t.hour}:${t.minute} ${t.period}`;};
  const timeMarkup=minute=>{const t=timeParts(minute);return `${t.hour}:${t.minute}<small>${t.period}</small>`;};
  const age=t=>{const n=Math.max(0,Math.floor((Date.now()-t)/60000));return n===0?'just now':n===1?'1 min ago':`${n} min ago`;};
  function dateLabel(value){const date=typeof value==='number'?C.dateForOffset(value):value;if(date===C.dateForOffset(0))return 'Today';if(date===C.dateForOffset(1))return 'Tomorrow';return new Intl.DateTimeFormat('en-US',{weekday:'short',month:'short',day:'numeric',timeZone:'UTC'}).format(new Date(date+'T12:00:00Z'));}
  function dateOptions(){const dates=Array.from({length:7},(_,i)=>C.dateForOffset(i+1));return (!dates.includes(state.draft.date)?`<option value="0" selected disabled>${dateLabel(state.draft.date)} · choose a date</option>`:'')+dates.map((date,i)=>`<option value="${i+1}" ${state.draft.date===date?'selected':''}>${dateLabel(date)}</option>`).join('');}
  function announce(message){root.querySelector('.sf-announcement').textContent=message;}
  function persist(){try{localStorage.setItem(storageKey,JSON.stringify({state,settings,bracelet:simulatedBracelet,session}));}catch{announce('Browser storage is unavailable. Changes will last for this visit.');}}
  function icons(){if(globalThis.lucide)globalThis.lucide.createIcons({attrs:{width:20,height:20}});}
  function dispatch(event){state=C.reduce(state,event);persist();render();}
  function toolbar(title,left='',right='',simple=false){return `<div class="sf-toolbar ${simple?'sf-simple':''}">${left||'<span></span>'}<h1>${title}</h1>${right||'<span></span>'}</div>`;}
  function backToolbar(title,backAction='back'){return toolbar(title,action(backAction,icon('chevron-left'),'sf-back','aria-label="Back"'),'',true);}
  function tabs(active){return `<nav class="sf-tabbar" aria-label="Main navigation">${[['home','house','Home'],['history','clock-3','History'],['alarm','alarm-clock','Alarms'],['bracelet','watch','Bracelet']].map(([key,i,label])=>action('nav',`${icon(i)}<span>${label}</span>`,'',`data-screen="${key}" ${active===key?'aria-current="page"':''}`)).join('')}</nav>`;}
  const sessionViews=globalThis.SmartifySessionViews.create({icon,action,toolbar,backToolbar,tabs,age,timeText,dateLabel,getSession:()=>session,getAlarm:()=>state});
  function modelCanvas(interactive=false){const hint=!interactive?'':exploreMode==='inside'?' Labeled exploded view: Shell, Controller, Driver, Motor, Battery, Power and Strap. Drag to rotate, pinch to zoom, or tap a part or its name. Separate SDA, SCL and GND wires connect model terminals. Dashed leads and physical routing are illustrative. Tap empty space to restore the overview. Component, Show all and View controls provide keyboard alternatives.':' Drag to rotate, pinch to zoom, or tap the bracelet to preview a rhythm. Angle, playback and View controls provide button alternatives.';return `<canvas class="sf-bracelet-canvas" data-interactive="${interactive}" role="img" aria-label="Smoked-black concept bracelet with a platinum silver edge.${hint}">Concept bracelet.</canvas><span class="sf-canvas-fallback" hidden>Model preview unavailable.</span>`;}
  function welcome(){return `<div class="sf-welcome"><div class="sf-welcome-brand"><h1>Smartify</h1><p>A quieter way to stay aware.</p></div><div class="sf-welcome-model"><div class="sf-light-sweep" aria-hidden="true"></div>${modelCanvas()}</div><div class="sf-welcome-credit"><p>Developed by</p><div><span>Ken · Raul · Tianji</span></div></div><div class="sf-welcome-entry">${action('enter','Enter Smartify '+icon('arrow-right'),'sf-enter')}<p>Opening automatically</p></div></div>`;}
  function startIntro(){
    intro?.pause();intro=E.createIntro({delay:1500,onFinish:manual=>{welcomeVisible=false;settings.welcomeSeen=true;intro=null;render();restorePickerFields(welcomePickerDraft);welcomePickerDraft=null;if(manual)persist();announce('Smartify. '+({alarm:'Alarms',editor:'Alarm editor',alerts:'Bracelet alerts'}[state.screen]||state.screen)+'.');}});
    if(document.hidden||!wallpaperVisible)intro.pause();
  }
  function partInfo(){const p=H.parts[selectedPart];return `<h2>${p.name}</h2><p class="sf-part-evidence">${p.evidence}</p><p class="sf-part-description">${p.description}</p><details class="sf-part-detail"><summary class="cursor-interaction">Technical detail</summary><p>${p.detail}</p></details>`;}
  function sourceNotes(){return `<details class="sf-source-notes"><summary class="cursor-interaction">Source notes</summary><p>Based on the team’s October 14 bracelet battery demo: breadboard-mounted boards, a separate coin motor, an external pouch battery and jumper leads. The wearable shell and exploded placement remain conceptual.</p><p>Nano shape and header positions also reference the <a href="https://docs.arduino.cc/resources/pinouts/ABX00027-full-pinout.pdf" target="_blank" rel="noopener noreferrer">Arduino pinout</a>. Small board details are simplified.</p><p>Control path: bracelet code at ab53f51 uses Nano 33 IoT → DRV2605L → motor. The September 30 MOSFET drawing is an earlier revision.</p><p>The model simplifies board details and wire routes. Before building, confirm the driver pad order, power-module model, supply pins and motor terminals with the hardware team.</p></details>`;}
  function wiring(){return `<details class="sf-wiring" ${wiringOpen?'open':''}><summary class="cursor-interaction">Wiring <span>3 documented connections</span></summary><p class="sf-wiring-intro">Nano 33 IoT → DRV2605L<br>From the reviewed bracelet README.</p><div class="sf-pin-table"><table><thead><tr><th scope="col">Nano 33 IoT</th><th scope="col">DRV2605L</th></tr></thead><tbody>${H.pins.map(pin=>`<tr><td>${pin.from}</td><td>${pin.to}</td></tr>`).join('')}</tbody></table></div><p>Inside shows separate solid SDA, SCL and GND wires. Circuit groups the I²C signals into one control path.</p><p>Dashed leads show the power and motor paths. Confirm pad order, supply pins and routing with the hardware team before wiring the hardware.</p></details>`;}
  function circuit(){const node=(part,label,cls)=>action('select-part',`<span>${label}</span><small>${H.parts[part].short}</small>`,'sf-circuit-node '+cls,`data-part="${part}" aria-label="Inspect ${H.parts[part].name}" aria-pressed="${selectedPart===part}"`);return `<div class="sf-circuit" data-selected="${selectedPart}" data-links="${H.activeLinks(selectedPart).join(' ')}" role="group" aria-label="Functional circuit map. Battery to power module to controller. Controller sends I2C commands to the driver, which drives the motor. Dashed lines have unconfirmed pin details.">
      <svg class="sf-circuit-wires" viewBox="0 0 320 345" preserveAspectRatio="none" aria-hidden="true"><defs><marker id="sf-wire-arrow" viewBox="0 0 8 8" refX="7" refY="4" markerWidth="5" markerHeight="5" orient="auto-start-reverse"><path d="M1 1L7 4L1 7" fill="none" stroke="currentColor" stroke-width="1.4"/></marker></defs><path class="sf-wire-battery sf-wire-functional" d="M73 83V150" marker-end="url(#sf-wire-arrow)"/><path class="sf-wire-supply sf-wire-functional" d="M134 177H154V55H186" marker-end="url(#sf-wire-arrow)"/><path class="sf-wire-control" d="M247 83V150" marker-end="url(#sf-wire-arrow)"/><path class="sf-wire-drive sf-wire-functional" d="M247 205V270" marker-end="url(#sf-wire-arrow)"/><text x="17" y="121">Power</text><text x="263" y="121">I²C</text><text x="263" y="242">Drive</text></svg>
      ${node('battery','LiPo','sf-node-battery')}${node('power','Supply','sf-node-power')}${node('controller','Nano 33 IoT','sf-node-controller')}${node('driver','DRV2605L','sf-node-driver')}${node('motor','Vibration','sf-node-motor')}
    </div><p class="sf-model-gesture">Functional map · select a component</p>`;}
  function insideComparison(){
    const visual=insideView==='photo'?P.markup(selectedPart,H.parts):modelCanvas(true);
    const tools=insideView==='photo'?`<div class="sf-inspection-tools"><p class="sf-model-gesture">Tap a marker to match a component</p></div>`:`<div class="sf-inspection-tools"><p class="sf-model-gesture sf-focus-hint">Drag to turn · Tap a part to focus</p>${action('model-overview','Show all','sf-focus-reset','hidden aria-label="Show all components"')}</div><details class="sf-view-controls"><summary class="cursor-interaction">View controls <span id="sf-model-zoom">100%</span></summary><div class="sf-model-controls" role="group" aria-label="3D view controls">${action('model-left',icon('rotate-ccw'),'sf-model-control','aria-label="Rotate left"')}${action('model-right',icon('rotate-cw'),'sf-model-control','aria-label="Rotate right"')}${action('model-reset','Reset view','sf-model-reset')}${action('model-out',icon('minus'),'sf-model-control','aria-label="Zoom out"')}${action('model-in',icon('plus'),'sf-model-control','aria-label="Zoom in"')}</div></details>`;
    return `<div class="sf-inside-views" role="group" aria-label="Inside comparison">${[['model','3D Model'],['photo','Prototype Photo']].map(([key,label])=>action('inside-view',label,'',`id="sf-inside-${key}" data-view="${key}" aria-pressed="${insideView===key}" aria-controls="sf-inside-surface"`)).join('')}</div><div id="sf-inside-surface"><div class="sf-comparison-stage ${insideView==='photo'?'sf-photo-stage':'sf-model-stage sf-anatomy-stage'}"><div class="sf-comparison-visual">${visual}</div></div><div class="sf-comparison-tools">${tools}</div></div>`;
  }
  function comparisonRegion(){
    if(!P.parts[selectedPart])return null;
    const stage=root.querySelector('.sf-comparison-stage');if(!stage)return null;
    const visual=root.querySelector(insideView==='photo'?'.sf-photo-crop':'.sf-bracelet-canvas');
    if(!visual||insideView==='photo'&&root.querySelector('.sf-prototype-photo')?.dataset.failed==='true')return null;
    const box=stage.getBoundingClientRect(),target=visual.getBoundingClientRect();
    const region=insideView==='photo'?P.region(selectedPart,target.width):bracelet?.partRegion(selectedPart);
    return region?{...region,x:region.x+target.left-box.left,y:region.y+target.top-box.top}:null;
  }
  function switchInsideView(view){
    if(exploreMode!=='inside'||!['model','photo'].includes(view)||view===insideView)return;
    stopTrace();stopPlayback();
    const reduced=settings.reducedMotion||motionPreference.matches||document.hidden||!wallpaperVisible;
    const snapshot=reduced?null:comparison.capture(root.querySelector('.sf-comparison-stage'),root.querySelector('.sf-comparison-visual'),comparisonRegion);
    if(view==='photo')comparisonFocus=bracelet?.focusedPart()||null;
    insideView=view;render();
    comparison.run({snapshot,stage:root.querySelector('.sf-comparison-stage'),layer:root.querySelector('.sf-comparison-visual'),region:comparisonRegion,reduced});
    root.querySelector('#sf-inside-'+view)?.focus({preventScroll:true});
    announce(view==='photo'?'Prototype photo. '+P.selectionLabel(selectedPart,H.parts):'3D model. '+H.parts[selectedPart].name+'.');
  }
  function inspection(){return `${exploreMode==='circuit'?circuit():insideComparison()}
    <p class="sf-connection-summary" aria-label="Selected connection path">${H.routeLabel(selectedPart)}</p>
    <label class="sf-part-picker" for="sf-part"><span>Component</span><select id="sf-part" aria-label="Bracelet component">${Object.entries(H.parts).map(([key,p])=>`<option value="${key}" ${selectedPart===key?'selected':''}>${p.short}</option>`).join('')}</select></label>
    <section class="sf-part-info" aria-label="Selected component">${partInfo()}</section>
    ${wiring()}
    ${exploreMode==='inside'&&insideView==='photo'?'':`<div class="sf-trace-row">${action('trace-pulse',`${icon('play')}<span>Trace a pulse</span>`,'sf-trace-button','aria-label="Play signal path"')}<p class="sf-trace-status" role="status">On-screen explanation</p></div>`}
    ${sourceNotes()}<p class="sf-model-disclaimer">Prototype layout · simplified wire routes</p><div class="sf-spacer"></div>`;}
  function explore(){const p=C.patterns[state.pattern],head=`${backToolbar('Explore bracelet','bracelet')}<div class="sf-explore-modes" role="group" aria-label="Explore bracelet view">${[['bracelet','Bracelet'],['inside','Inside'],['circuit','Circuit']].map(([key,label])=>action('inspect-mode',label,'',`data-mode="${key}" aria-pressed="${exploreMode===key}"`)).join('')}</div>`;if(exploreMode!=='bracelet')return head+inspection();return `${head}
    <div class="sf-model-stage">${modelCanvas(true)}</div>
    <p class="sf-model-gesture">Drag to turn · Tap bracelet to preview</p>
    <div class="sf-model-angles" role="group" aria-label="Bracelet viewing angle">${[['front','Front'],['side','Side'],['inside','Underside']].map(([key,label])=>action('model-angle',label,'',`data-angle="${key}" aria-label="View bracelet ${label.toLowerCase()}" aria-pressed="${explorerAngle===key}"`)).join('')}</div>
    <details class="sf-view-controls" ${viewControlsOpen?'open':''}><summary class="cursor-interaction">View controls <span id="sf-model-zoom">100%</span></summary>
    <div class="sf-model-controls" role="group" aria-label="3D view controls">
      ${action('model-left',icon('rotate-ccw'),'sf-model-control','aria-label="Rotate left"')}
      ${action('model-right',icon('rotate-cw'),'sf-model-control','aria-label="Rotate right"')}
      ${action('model-reset','Reset view','sf-model-reset')}
      ${action('model-out',icon('minus'),'sf-model-control','aria-label="Zoom out"')}
      ${action('model-in',icon('plus'),'sf-model-control','aria-label="Zoom in"')}
    </div><div class="sf-orbit-row"><p>Pinch or scroll to zoom</p>${action('model-orbit',`${icon('rotate-3d')}<span>Auto rotate</span>`,'sf-model-orbit','aria-label="Auto rotate bracelet" aria-pressed="false"')}</div></details>
    <div class="sf-explore-learning">
      <div class="sf-pattern-options" role="group" aria-label="Preview an alert pattern">${Object.entries(C.patterns).map(([key,value])=>action('choose-pattern',value.name,'',`id="sf-preview-${key}" data-pattern="${key}" aria-pressed="${state.pattern===key}" aria-label="Preview ${value.name}"`)).join('')}</div>
      <h2>${p.title}</h2>
      <div class="sf-model-rhythm" aria-hidden="true">${p.segments.map((ms,i)=>`<span data-segment="${i}" data-tap="${i%2===0}" style="flex:${ms}"></span>`).join('')}<span class="sf-rhythm-position"></span></div>
      <div class="sf-model-playback">${action('play',icon('play'),'sf-play-button','aria-label="Play visual preview"')}<div><p class="sf-play-caption">Visual preview</p><p class="sf-preview-state">On-screen only</p></div></div>
      <p class="sf-model-disclaimer">Concept model · animated patterns</p>
    </div><div class="sf-spacer"></div>`;}
  function mountBracelet(){
    bracelet?.dispose();bracelet=null;
    const canvas=root.querySelector('.sf-bracelet-canvas');if(!canvas)return;
    const exploring=!welcomeVisible&&state.screen==='explore';
    try{bracelet=B.mount(canvas,{interactive:exploring,view:exploring?explorerView:undefined,explosion:exploring?explosionView:0,annotations:exploring&&exploreMode==='inside'?H:null,fontSize:settings.largeText?16:13,scene:root.dataset.wallpaper,reducedMotion:settings.reducedMotion||motionPreference.matches,onTap:part=>{if(exploreMode==='inside'){stopTrace();selectPart(part);}else togglePlayback();},onInteraction:kind=>{comparison.cancel();if(kind==='rotate'){explorerAngle='custom';updateModelAngles();}},onMotionChange:updateOrbitControl,onFocusChange:part=>{comparisonFocus=part;updateFocusControls(part);if(!part)announce('All components shown.');},onChange:view=>{explorerView=view;const label=root.querySelector('#sf-model-zoom');if(label)label.textContent=Math.round(view.zoom*100)+'%';}});}catch{}
    if(exploring){bracelet?.setExploded(exploreMode==='inside');bracelet?.selectPart(exploreMode==='inside'?selectedPart:null);}
    const fallback=root.querySelector('.sf-canvas-fallback');if(fallback)fallback.hidden=!!bracelet;
    root.querySelectorAll('.sf-model-controls button').forEach(button=>{button.disabled=!bracelet;});
    root.querySelectorAll('.sf-model-angles button').forEach(button=>{button.disabled=!bracelet;});
    updateOrbitControl(false);updateFocusControls(null);
    if(exploring&&exploreMode==='inside'&&insideView==='model'&&comparisonFocus)bracelet?.focusPart(comparisonFocus);
    const label=root.querySelector('#sf-model-zoom');if(label)label.textContent=Math.round(explorerView.zoom*100)+'%';
  }
  function updateModelAngles(){root.querySelectorAll('[data-angle]').forEach(button=>button.setAttribute('aria-pressed',String(button.dataset.angle===explorerAngle)));}
  function updateFocusControls(part){
    const button=root.querySelector('.sf-focus-reset');if(button)button.hidden=!part;
    const hint=root.querySelector('.sf-focus-hint');if(hint)hint.textContent=part?'Tap empty space to show all':'Drag to turn · Tap a part to focus';
  }
  function updateOrbitControl(active){const button=root.querySelector('[data-action="model-orbit"]');if(!button)return;button.setAttribute('aria-pressed',String(active));button.setAttribute('aria-label',active?'Stop rotating bracelet':'Auto rotate bracelet');const label=button.querySelector?.('span:last-child');if(label)label.textContent=active?'Stop rotation':'Auto rotate';button.disabled=!bracelet||settings.reducedMotion||motionPreference.matches;}
  function selectPart(part,quiet=false){
    if(!H.parts[part])return;comparison.cancel();selectedPart=part;if(!quiet)comparisonFocus=part;bracelet?.selectPart(part);if(exploreMode==='inside'&&!quiet)bracelet?.focusPart(part);
    const photo=root.querySelector('.sf-prototype-photo');if(photo){photo.dataset.selected=part;root.querySelector('.sf-photo-selection-shape').innerHTML=P.selection(part);root.querySelector('.sf-photo-current').textContent=P.selectionLabel(part,H.parts);}
    const field=root.querySelector('#sf-part');if(field)field.value=part;
    const info=root.querySelector('.sf-part-info');if(info)info.innerHTML=partInfo();
    const diagram=root.querySelector('.sf-circuit');if(diagram){diagram.dataset.selected=part;diagram.dataset.links=H.activeLinks(part).join(' ');}
    const summary=root.querySelector('.sf-connection-summary');if(summary)summary.textContent=H.routeLabel(part);
    root.querySelectorAll('[data-action="select-part"]').forEach(button=>button.setAttribute('aria-pressed',String(button.dataset.part===part)));
    if(!quiet)announce(H.parts[part].name+'. '+H.routeLabel(part)+'. '+H.parts[part].description);
  }
  function traceButton(label,playing=false){const button=root.querySelector('[data-action="trace-pulse"]');if(!button)return;button.innerHTML=icon(playing?'square':'play')+'<span>'+label+'</span>';button.setAttribute('aria-label',playing?'Stop signal path':label==='Replay pulse'?'Replay signal path':'Play signal path');icons();}
  function stopTrace(){
    const wasRunning=trace.running;cancelAnimationFrame(trace.raf);trace.running=false;trace.raf=0;bracelet?.pulse(0);
    const diagram=root.querySelector('.sf-circuit');if(diagram)diagram.dataset.tracing='false';
    if(wasRunning){traceButton('Trace a pulse');const label=root.querySelector('.sf-trace-status');if(label)label.textContent='Preview stopped';}
  }
  function startTrace(){
    if(trace.running){stopTrace();return;}stopPlayback();comparisonFocus=null;bracelet?.clearFocus();bracelet?.setAutoRotate(false);trace={running:true,raf:0,started:performance.now(),step:-1};traceButton('Stop preview',true);
    function tickTrace(now){
      if(!trace.running)return;const elapsed=now-trace.started,step=H.traceAt(elapsed),diagram=root.querySelector('.sf-circuit');
      if(step.index!==trace.step){trace.step=step.index;selectPart(step.part,true);const label=root.querySelector('.sf-trace-status');if(label)label.textContent=step.label;announce(step.copy);}
      if(diagram){diagram.dataset.tracing=String(!step.done);diagram.dataset.flow=step.connection;}
      const reduced=settings.reducedMotion||motionPreference.matches;bracelet?.pulse(step.part==='motor'&&!step.done&&!reduced?Math.sin(elapsed*.045)*.018:0);
      if(step.done){trace.running=false;trace.raf=0;traceButton('Replay pulse');const label=root.querySelector('.sf-trace-status');if(label)label.textContent='Signal path complete';announce('Signal path complete. Controller, driver, motor.');return;}
      trace.raf=requestAnimationFrame(tickTrace);
    }
    tickTrace(performance.now());
  }
  function alarm(){return `${toolbar('Alarms')}<div class="sf-alarm-focus"><div class="sf-result-time">${timeMarkup(state.saved.minute)}</div><p>${dateLabel(state.saved.date)} · Eastern Time</p><p class="sf-alarm-verification">Confirmed ${age(state.saved.confirmedAt)} · simulated</p>${state.pendingCheck?'<p class="sf-pending-copy">Your latest change still needs a check.</p>':''}${action('edit',state.pendingCheck?'Check saved alarm':state.hasDraft?'Continue your draft':'Change alarm','sf-text-action')}</div><p class="sf-footnote">One-time alarm · concept feature</p><div class="sf-spacer"></div>${tabs('alarm')}`;}
  function wheel(){const t=timeParts(state.draft.minute),prev=(n,max)=>n===1?max:n-1,next=(n,max)=>n===max?1:n+1;return `<div class="sf-wheel" aria-label="Alarm time picker"><div class="sf-wheel-col"><span class="sf-ghost" data-wheel="hour-before" aria-hidden="true">${prev(prev(t.hour,12),12)}</span>${action('step',String(prev(t.hour,12)),'',`data-unit="hour" data-step="-1" aria-label="Previous hour"`)}<input id="sf-hour" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="2" value="${t.hour}" aria-label="Hour" autocomplete="off">${action('step',String(next(t.hour,12)),'',`data-unit="hour" data-step="1" aria-label="Next hour"`)}<span class="sf-ghost" data-wheel="hour-after" aria-hidden="true">${next(next(t.hour,12),12)}</span></div><div class="sf-wheel-col"><span class="sf-ghost" data-wheel="minute-before" aria-hidden="true">${pad((+t.minute+58)%60)}</span>${action('step',pad((+t.minute+59)%60),'','data-unit="minute" data-step="-1" aria-label="Previous minute"')}<input id="sf-minute" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="2" value="${t.minute}" aria-label="Minute" autocomplete="off">${action('step',pad((+t.minute+1)%60),'','data-unit="minute" data-step="1" aria-label="Next minute"')}<span class="sf-ghost" data-wheel="minute-after" aria-hidden="true">${pad((+t.minute+2)%60)}</span></div><div class="sf-wheel-col"><span class="sf-ghost" aria-hidden="true"></span><span class="sf-ghost" aria-hidden="true"></span><select id="sf-period" aria-label="AM or PM"><option ${t.period==='AM'?'selected':''}>AM</option><option ${t.period==='PM'?'selected':''}>PM</option></select>${action('period',t.period==='AM'?'PM':'AM','','aria-label="Switch AM or PM"')}<span class="sf-ghost" aria-hidden="true"></span></div></div>`;}
  function editor(){
    if(state.phase==='saving')return `${toolbar('Wake-up alarm')}<div class="sf-message-page" role="status"><div class="sf-saving-dot" aria-hidden="true"></div><h2>${saveMessage}</h2><p>Waiting for simulated confirmation.</p><div class="sf-result-time">${timeMarkup(state.draft.minute)}</div><p>${dateLabel(state.draft.date)} · Eastern Time</p></div>`;
    if(state.phase==='checking')return `${toolbar('Wake-up alarm')}<div class="sf-notice">Household alerts paused</div><div class="sf-message-page" role="status"><div class="sf-saving-dot" aria-hidden="true"></div><h2>Checking your saved alarm</h2><p>Your draft is kept while we check.</p><div class="sf-result-time">${timeMarkup(state.draft.minute)}</div><p>Simulated readback</p></div>`;
    if(state.phase==='saved')return `${toolbar('Wake-up alarm')}<div class="sf-notice">Household alerts paused</div><div class="sf-message-page sf-saved-page">${icon('circle-check')}<h2>Saved on bracelet</h2><p>Verified just now · simulated</p><div class="sf-result-time">${timeMarkup(state.saved.minute)}</div><p>${dateLabel(state.saved.date)} · Eastern Time</p><p class="sf-footnote">Closing setup automatically…</p>${action('finish','Return Home','sf-secondary')}</div>`;
    if(state.phase==='uncertain')return `${toolbar('Wake-up alarm')}<div class="sf-message-page">${icon('unplug')}<h2>Your draft is kept.</h2><p>We couldn’t confirm this change.<br>Reconnect to check.</p><div class="sf-result-time">${timeMarkup(state.draft.minute)}</div><p>Draft on this phone</p><p class="sf-footnote">Last confirmed: ${timeText(state.saved.minute)}</p>${action('reconnect','Reconnect to check','sf-primary')}${action('later','Keep draft for later','sf-secondary')}</div>`;
    return `${toolbar('Wake-up alarm',action('cancel','Cancel'),action('save','Save'))}<div class="sf-notice">Household alerts paused</div>${wheel()}<div class="sf-group"><label class="sf-row" for="sf-date"><span>Date</span><select id="sf-date" aria-label="Alarm date">${dateOptions()}</select></label><div class="sf-row"><span>Time zone</span><span class="sf-row-value">Eastern Time</span></div>${action('wake-guide','<span>Vibration</span><span class="sf-row-value">Wake-up'+icon('chevron-right')+'</span>','sf-row')}</div><p class="sf-footnote">Save this alarm to your bracelet.</p><p class="sf-error" role="alert"></p>`;
  }
  function guide(){const p=C.patterns[state.pattern];return `${backToolbar('Alert guide')}<div class="sf-guide-select"><select id="sf-pattern" aria-label="Alert type">${Object.entries(C.patterns).map(([key,value])=>`<option value="${key}" ${state.pattern===key?'selected':''}>${value.name}</option>`).join('')}</select>${icon('chevron-down')}</div><div class="sf-guide-hero"><h2>${p.title}</h2><div class="sf-pulse-track" aria-hidden="true">${p.segments.map((ms,i)=>`<span class="sf-pulse-segment" data-segment="${i}" style="flex:${ms}">${i%2===0?'<span class="sf-pulse-bar"></span>':''}</span>`).join('')}</div><div class="sf-pulse-labels" aria-hidden="true">${p.segments.map((ms,i)=>`<span style="flex:${ms}">${i%2===0?'Tap':'Pause'}</span>`).join('')}</div></div><div class="sf-play-area">${action('play',icon('play'),'sf-play-button','aria-label="Play visual preview"')}<p class="sf-play-caption">Concept pattern</p><p class="sf-preview-state">On-screen only</p></div>${action('details',`Playback details${icon(details?'chevron-up':'chevron-right')}`,'sf-details-button',`aria-expanded="${details}"`)}${details?`<div class="sf-details"><p>${p.description}</p><p>These animations demonstrate proposed vibration patterns. The final patterns will be set after motor testing.</p>${action('restart','Replay from the beginning','sf-text-action')}</div>`:''}<div class="sf-spacer"></div>`;}
  function appearanceControls(){return `<div class="sf-appearance-preview" aria-hidden="true">${Object.keys(A.scenes).map(scene=>`<div class="sf-scenery" data-scene="${scene}"></div>`).join('')}</div><label class="sf-settings-item sf-wallpaper-picker" for="sf-wallpaper"><span>Atmosphere</span><select id="sf-wallpaper" class="cursor-interaction" aria-label="Wallpaper"><option value="auto" ${settings.wallpaper==='auto'?'selected':''}>Automatic</option>${Object.entries(A.scenes).map(([key,label])=>`<option value="${key}" ${settings.wallpaper===key?'selected':''}>${label}</option>`).join('')}</select></label><p class="sf-appearance-help">Automatic follows your local time.</p>`;}
  function updateWallpaper(){
    const appearance=A.resolveAppearance(settings.wallpaper);
    root.dataset.wallpaper=appearance.phase;root.dataset.wallpaperMode=appearance.mode;
    bracelet?.scene(appearance.phase);
    root.querySelectorAll('[data-scene]').forEach(layer=>{
      const scene=layer.dataset.scene;
      layer.style.opacity=scene===appearance.from?'1':scene===appearance.to?String(appearance.mix):'0';
      layer.style.zIndex=scene===appearance.to&&appearance.from!==appearance.to?'1':'0';
    });
    const label=root.querySelector('#sf-wallpaper-label');
    if(label)label.textContent=(appearance.mode==='auto'?'Automatic · ':'Preview · ')+A.scenes[appearance.phase];
    const source=root.querySelector('#sf-wallpaper-source');if(source)source.textContent=appearance.mode==='auto'?'Local time':'Fixed scene';
    root.classList.toggle('sf-wallpaper-paused',document.hidden||!wallpaperVisible||(!welcomeVisible&&state.screen!=='home'));
  }
  function settingsPage(){return `${backToolbar('Settings','home')}<div class="sf-list-group">${action('alerts',`<span>Bracelet alerts</span>${icon('chevron-right')}`,'sf-list-row')}</div>${appearanceControls()}<label class="sf-settings-item" for="sf-reduced"><span>Reduce motion</span><input id="sf-reduced" class="sf-switch cursor-interaction" type="checkbox" ${settings.reducedMotion?'checked':''}></label><label class="sf-settings-item" for="sf-larger"><span>Larger text</span><input id="sf-larger" class="sf-switch cursor-interaction" type="checkbox" ${settings.largeText?'checked':''}></label>${action('welcome',`<span>Replay welcome</span>${icon('play')}`,'sf-settings-item sf-replay-welcome')}<details class="sf-demo-tools" ${demoToolsOpen?'open':''}><summary class="cursor-interaction">Demo tools</summary><label class="sf-settings-item" for="sf-failure"><span>Interrupt next save<small>Simulate a lost confirmation.</small></span><input id="sf-failure" class="sf-switch cursor-interaction" type="checkbox" ${settings.nextFailure?'checked':''}></label>${action('reset','Reset demo','sf-secondary')}<p class="sf-footnote">Connections and alarm saves use simulated data stored in this browser.</p></details><div class="sf-about"><p>Smartify · Browser demo 2.0</p><p>Browser edition. All connections, alarms and vibrations are simulated.</p><p>Developed by<br>Ken · Raul · Tianji</p></div><div class="sf-spacer"></div>`;}

  function render(){
    if(trace.running)stopTrace();
    const wiringPanel=root.querySelector('.sf-wiring');if(wiringPanel)wiringOpen=!!wiringPanel.open;
    const focused=document.activeElement?.id,tools=root.querySelector('.sf-demo-tools'),controls=root.querySelector('.sf-view-controls');if(tools)demoToolsOpen=tools.open;if(controls)viewControlsOpen=controls.open;motion.cancel();comparison.cancel();
    const before=root.querySelector('.sf-bracelet-canvas')?.getBoundingClientRect();
    if(bracelet&&screen.dataset.screen==='explore'){explosionView=bracelet.getExplosion();explorerView=bracelet.overviewView();}
    bracelet?.dispose();bracelet=null;
    const reduced=settings.reducedMotion||motionPreference.matches,route=welcomeVisible?'welcome':state.screen,key=route==='editor'?route+':'+state.phase:route;
    root.classList.toggle('sf-reduce-motion',reduced);root.classList.toggle('sf-large-text',settings.largeText);screen.dataset.screen=route;
    content.innerHTML=`<section class="sf-page ${welcomeVisible?'sf-welcome-page':''}">${welcomeVisible?welcome():({home:sessionViews.home,history:sessionViews.history,bracelet:sessionViews.bracelet,alerts:sessionViews.alerts,alarm,editor,guide,explore,devices:sessionViews.bracelet,settings:settingsPage}[state.screen]||sessionViews.home)()}</section>`;
    updateWallpaper();mountBracelet();icons();if(!welcomeVisible&&['guide','explore'].includes(state.screen))updatePlayback();
    motion.run({from:renderedRoute,to:key,page:content.firstElementChild,model:root.querySelector('.sf-bracelet-canvas'),before,reduced:reduced||document.hidden});renderedRoute=key;
    if(focused){const field=root.querySelector('#'+focused);field?.focus({preventScroll:true});}
  }
  function setDraft(event){state=C.reduce(state,event);persist();}
  function pickerFields(){
    if(welcomeVisible||state.screen!=='editor'||state.phase!=='editing')return null;
    return Object.fromEntries(['sf-hour','sf-minute','sf-period'].map(id=>[id,root.querySelector('#'+id)?.value]));
  }
  function restorePickerFields(fields){
    if(!fields||state.screen!=='editor'||state.phase!=='editing')return;
    for(const [id,value] of Object.entries(fields)){const field=root.querySelector('#'+id);if(field)field.value=value;}
  }
  function sessionDispatch(event){
    const next=S.reduce(session,event);if(next===session)return;
    // Bluetooth simulation callbacks can arrive while a different screen is being edited.
    const fields=pickerFields();if(fields)readPicker();
    session=next;persist();render();restorePickerFields(fields);
  }
  function confirmRules(){
    clearTimeout(rulesTimer);if(session.connection!=='connected'||!S.pending(session))return;
    const token=session.token,revision=session.revision,generation=sessionGeneration;
    rulesTimer=setTimeout(()=>{if(generation!==sessionGeneration)return;const before=session;sessionDispatch({type:'RULES_CONFIRMED',token,revision});if(session!==before&&!S.pending(session)){announce('Bracelet alerts saved. Simulated confirmation.');}},700);
  }
  function sessionAction(name,button){
    if(name==='scan'){
      sessionDispatch({type:'SCAN'});const token=session.token,generation=sessionGeneration;
      setTimeout(()=>{if(generation===sessionGeneration){sessionDispatch({type:'FOUND',token});announce(session.result);}},700);
    }else if(name==='select-device')sessionDispatch({type:'SELECT',id:button.dataset.device});
    else if(name==='connect'){
      sessionDispatch({type:'CONNECT'});const token=session.token,generation=sessionGeneration;
      setTimeout(()=>{if(generation!==sessionGeneration)return;sessionDispatch({type:'CONNECTED',token});if(session.connection==='connected'){confirmRules();announce(session.result);}},800);
    }else if(name==='disconnect'){clearTimeout(rulesTimer);sessionDispatch({type:'DISCONNECT'});announce(session.result);}
    else if(name==='refresh'){sessionDispatch({type:'SYNC',token:session.token,events:session.history});showToast(session.result);announce(session.result);}
    else if(name==='vibrate'){sessionDispatch({type:'VIBRATE'});showToast(session.result);announce(session.result);}
    else if(name==='simulate'){
      const kind=root.querySelector('#sf-event-source')?.value||'doorbell';sessionDispatch({type:'DEMO_EVENT',kind});const source=root.querySelector('#sf-event-source');if(source)source.value=kind;announce(session.result);
    }
  }
  function readPicker(){const h=root.querySelector('#sf-hour'),m=root.querySelector('#sf-minute'),period=root.querySelector('#sf-period');if(!h||!m||!period)return true;const hour=Number(h.value),minute=Number(m.value);const valid=/^\d{1,2}$/.test(h.value)&&/^\d{1,2}$/.test(m.value)&&Number.isInteger(hour)&&hour>=1&&hour<=12&&Number.isInteger(minute)&&minute>=0&&minute<=59;const error=root.querySelector('.sf-error');if(!valid){if(error)error.textContent='Enter an hour from 1–12 and minutes from 00–59.';return false;}if(error)error.textContent='';setDraft({type:'DRAFT',minute:(hour%12)*60+minute+(period.value==='PM'?720:0)});updateWheelLabels();return true;}
  function updateWheelLabels(){const t=timeParts(state.draft.minute);for(const [unit,value] of [['hour',t.hour],['minute',+t.minute]]){for(const step of [-1,1]){const el=root.querySelector(`[data-action="step"][data-unit="${unit}"][data-step="${step}"]`);if(el)el.textContent=unit==='hour'?((value-1+step+12)%12)+1:pad((value+step+60)%60);}for(const [suffix,offset] of [['before',-2],['after',2]]){const el=root.querySelector(`[data-wheel="${unit}-${suffix}"]`);if(el)el.textContent=unit==='hour'?((value-1+offset+12)%12)+1:pad((value+offset+60)%60);}}const period=root.querySelector('[data-action="period"]');if(period)period.textContent=t.period==='AM'?'PM':'AM';}
  function showToast(message){const host=root.querySelector('.sf-toast-host');if(!host)return;clearTimeout(toastTimer);host.textContent=message;host.classList.add('sf-toast-visible');toastTimer=setTimeout(()=>{host.classList.remove('sf-toast-visible');},3600);}
  function finishSetup(){if(state.phase!=='saved')return;transaction++;dispatch({type:'FINISH'});showToast('Alarm saved · '+timeText(state.saved.minute));announce('Alarm verified. Setup finished.');}
  function scheduleFinish(){const id=transaction;setTimeout(()=>{if(id===transaction&&state.phase==='saved')finishSetup();},1000);}
  function checkSavedAlarm(){
    if(state.phase!=='checking')return;const id=++transaction;
    announce('Checking the saved alarm. Your draft is kept.');
    setTimeout(()=>{if(id!==transaction||state.phase!=='checking')return;dispatch({type:'READBACK',record:simulatedBracelet});if(state.phase==='saved'){announce('Your alarm was already saved.');scheduleFinish();}else if(state.phase==='editing'){showToast('Checked. Your draft is ready to save.');announce('The saved alarm differs. Review your draft before saving.');}},1000);
  }
  function startSave(){
    if(!readPicker()||state.phase!=='editing')return;
    if(state.draft.date<C.dateForOffset(1)||state.draft.date>C.dateForOffset(7)){root.querySelector('.sf-error').textContent='Choose a date in the next seven days.';return;}
    const fail=settings.nextFailure,id=++transaction;settings.nextFailure=false;saveMessage='Saving to bracelet…';dispatch({type:'SAVE'});announce('Saving to the simulated bracelet.');
    setTimeout(()=>{if(id===transaction&&state.phase==='saving'){simulatedBracelet={...state.draft,enabled:true,confirmedAt:Date.now()};saveMessage='Checking the saved alarm…';persist();render();}},650);
    setTimeout(()=>{if(id===transaction&&state.phase==='saving'){dispatch({type:fail?'UNCERTAIN':'CONFIRMED'});announce(fail?'Connection interrupted. Your draft is kept.':'Alarm verified on the simulated bracelet.');if(!fail)scheduleFinish();}},1400);
  }
  function showModal(kind){modal=kind;content.inert=true;const reset=kind==='reset';modalHost.innerHTML=`<div class="sf-modal" role="dialog" aria-modal="true" aria-labelledby="sf-modal-heading"><h2 id="sf-modal-heading">${reset?'Reset this demo?':'Discard your changes?'}</h2><p>${reset?'Return to the sample 7:00 AM alarm and clear this demo’s settings.':'The alarm already saved on your bracelet will stay unchanged.'}</p>${action('close-modal',reset?'Keep exploring':'Keep editing','sf-primary')}${action('confirm-modal',reset?'Reset demo':'Discard changes','sf-secondary sf-danger')}</div>`;icons();modalHost.querySelector('button')?.focus({preventScroll:true});}
  function closeModal(){modal=null;content.inert=false;modalHost.innerHTML='';root.querySelector('[data-action="'+(state.screen==='settings'?'reset':'cancel')+'"]')?.focus({preventScroll:true});}
  function stopPlayback(){cancelAnimationFrame(play.raf);bracelet?.pulse(0);play={status:'idle',elapsed:0,started:0,raf:0};}
  function updatePlayback(){const button=root.querySelector('[data-action="play"]');if(!button)return;const playing=play.status==='playing',paused=play.status==='paused',ended=play.status==='ended';button.innerHTML=icon(playing?'pause':ended?'rotate-ccw':'play');button.setAttribute('aria-label',playing?'Pause visual preview':paused?'Resume visual preview':ended?'Replay visual preview':'Play visual preview');root.querySelector('.sf-preview-state').textContent=playing?'Playing · on-screen only':paused?'Paused':ended?'Preview complete':'On-screen only';icons();updatePulse();}
  function updatePulse(){const reduced=settings.reducedMotion||motionPreference.matches,pulse=B.samplePulse(C.patterns[state.pattern].segments,play.elapsed,play.status==='playing',reduced);root.querySelectorAll('[data-segment]').forEach(el=>el.classList.toggle('sf-on',pulse.tapping&&+el.dataset.segment===pulse.segment));bracelet?.pulse(pulse.offset,pulse);const marker=root.querySelector('.sf-rhythm-position');if(marker){marker.style.left=(pulse.progress*100)+'%';marker.style.opacity=play.status==='idle'?'0':'1';}const phase=root.querySelector('.sf-model-phase');if(phase)phase.textContent=reduced?'Motion reduced':play.status==='paused'?'Paused':pulse.phase;}
  function tick(now){if(play.status!=='playing'||!['guide','explore'].includes(state.screen))return;const total=C.patterns[state.pattern].segments.reduce((a,b)=>a+b,0);play.elapsed=Math.min(total,now-play.started);updatePulse();if(play.elapsed>=total){play.status='ended';updatePlayback();announce('Visual preview complete. '+C.patterns[state.pattern].title+'.');return;}play.raf=requestAnimationFrame(tick);}
  function togglePlayback(){if(play.status==='playing'){cancelAnimationFrame(play.raf);play.elapsed=performance.now()-play.started;play.status='paused';announce('Visual preview paused.');}else{if(play.status!=='paused')play.elapsed=0;play.started=performance.now()-play.elapsed;play.status='playing';play.raf=requestAnimationFrame(tick);announce(C.patterns[state.pattern].name+'. '+C.patterns[state.pattern].title+'. Visual preview playing.');}updatePlayback();}
  root.addEventListener('click',event=>{const button=event.target.closest('button[data-action]');if(!button||!root.contains(button)||button.disabled)return;const a=button.dataset.action;
    if(a==='enter'){intro?.finish(true);return;}
    if(a==='welcome'){showWelcome();return;}
    if(['scan','select-device','connect','disconnect','refresh','vibrate','simulate'].includes(a)){sessionAction(a,button);return;}
    if(a==='inspect-mode'){if(!['bracelet','inside','circuit'].includes(button.dataset.mode))return;stopTrace();stopPlayback();exploreMode=button.dataset.mode;render();announce(exploreMode==='bracelet'?'Bracelet view.':exploreMode==='inside'?(insideView==='photo'?'Prototype photo. Select a marker or use Component.':'Exploded view. Select a component to learn about it.'):'Functional circuit map.');return;}
    if(a==='inside-view'){switchInsideView(button.dataset.view);return;}
    if(a==='select-part'){stopTrace();selectPart(button.dataset.part);return;}
    if(a==='trace-pulse'){startTrace();return;}
    if(a==='choose-pattern'){stopPlayback();dispatch({type:'PATTERN',pattern:button.dataset.pattern});togglePlayback();return;}
    if(a.startsWith('model-')){if(!bracelet)return;if(a==='model-overview'){stopTrace();bracelet.clearFocus();root.querySelector('#sf-part')?.focus({preventScroll:true});return;}if(a==='model-left')bracelet.rotate(-26);else if(a==='model-right')bracelet.rotate(26);else if(a==='model-in')bracelet.zoom(1.15);else if(a==='model-out')bracelet.zoom(1/1.15);else if(a==='model-reset'||a==='model-angle'){explorerAngle=a==='model-reset'?'signature':button.dataset.angle;bracelet.focus(explorerAngle);updateModelAngles();}else if(a==='model-orbit'){bracelet.setAutoRotate(!bracelet.isAutoRotating());announce(bracelet.isAutoRotating()?'Bracelet rotation started. Touch the model to stop.':'Bracelet rotation stopped.');return;}announce(a==='model-reset'?'View reset.':a==='model-angle'?button.dataset.angle+' view.':'Bracelet view adjusted.');return;}
    if(a==='play'){togglePlayback();return;}if(a==='restart'){stopPlayback();togglePlayback();return;}if(a==='details'){details=!details;render();return;}
    if(a==='close-modal'){closeModal();return;}if(a==='confirm-modal'){const reset=modal==='reset';closeModal();stopTrace();stopPlayback();transaction++;if(reset){clearTimeout(rulesTimer);sessionGeneration++;session=S.createState();state=C.createState();simulatedBracelet={...state.saved};explorerView=B.normalizeView();explorerAngle='signature';exploreMode='bracelet';insideView='model';comparisonFocus=null;selectedPart='controller';explosionView=0;wiringOpen=false;settings={reducedMotion:false,largeText:false,nextFailure:false,wallpaper:'auto',welcomeSeen:true};persist();render();announce('Demo reset.');}else{dispatch({type:'CANCEL'});announce('Changes discarded. Setup ended.');}return;}
    if(a==='reset'){showModal('reset');return;}
    if(a==='cancel'){if(state.hasDraft)showModal('discard');else dispatch({type:'CANCEL'});return;}
    if(a==='save'){startSave();return;}
    if(a==='step'){if(!readPicker())return;const t=timeParts(state.draft.minute);const step=Number(button.dataset.step);if(button.dataset.unit==='hour'){t.hour=((t.hour-1+step+12)%12)+1;}else t.minute=(+t.minute+step+60)%60;setDraft({type:'DRAFT',minute:(t.hour%12)*60+Number(t.minute)+(t.period==='PM'?720:0)});render();return;}
    if(a==='period'){if(!readPicker())return;setDraft({type:'DRAFT',minute:(state.draft.minute+720)%1440});render();return;}
    if(a==='wake-guide'&&!readPicker())return;
    stopTrace();stopPlayback();details=false;
    if(a==='edit'){dispatch({type:'EDIT'});checkSavedAlarm();}
    else if(a==='finish')finishSetup();
    else if(a==='reconnect'){dispatch({type:'RECONNECT'});checkSavedAlarm();}
    else if(a==='later')dispatch({type:'LATER'});
    else if(a==='guide'||a==='wake-guide')dispatch({type:'GUIDE',pattern:a==='wake-guide'?'wake':state.pattern});
    else if(a==='back')dispatch({type:'BACK'});
    else if(a==='nav')dispatch({type:'NAV',screen:button.dataset.screen});
    else if(['home','alarm','history','bracelet','alerts','devices','settings','explore'].includes(a))dispatch({type:'NAV',screen:a});
  });
  root.addEventListener('change',event=>{if(event.target.dataset.rule){sessionDispatch({type:'SET_RULE',key:event.target.dataset.rule,enabled:event.target.checked});confirmRules();announce(S.settingsStatus(session));return;}const id=event.target.id;if(id==='sf-part'){stopTrace();selectPart(event.target.value);return;}if(id==='sf-wallpaper'){settings.wallpaper=A.normalizeMode(event.target.value);updateWallpaper();persist();announce(settings.wallpaper==='auto'?'Wallpaper follows local time.':A.scenes[settings.wallpaper]+' wallpaper selected.');return;}if(['sf-hour','sf-minute','sf-period'].includes(id)){readPicker();return;}if(id==='sf-date'){setDraft({type:'DRAFT',day:Number(event.target.value)});return;}if(id==='sf-pattern'){stopPlayback();dispatch({type:'PATTERN',pattern:event.target.value});return;}if(id==='sf-reduced'||id==='sf-larger'||id==='sf-failure'){settings[id==='sf-reduced'?'reducedMotion':id==='sf-larger'?'largeText':'nextFailure']=event.target.checked;persist();render();}});
  root.addEventListener('error',event=>{if(event.target?.dataset?.prototypeImage){comparison.cancel();const photo=root.querySelector('.sf-prototype-photo');if(photo)photo.dataset.failed='true';}},true);
  root.addEventListener('pointerdown',event=>{if(event.target.closest?.('.sf-comparison-stage'))comparison.cancel();});
  root.addEventListener('focusin',()=>{if(welcomeVisible)intro?.pause();});
  root.addEventListener('focusout',event=>{if(welcomeVisible&&!root.contains(event.relatedTarget)&&!document.hidden&&wallpaperVisible)intro?.resume();});
  root.addEventListener('keydown',event=>{if(modal){if(event.key==='Escape'){event.preventDefault();closeModal();}if(event.key==='Tab'){const buttons=[...modalHost.querySelectorAll('button')],first=buttons[0],last=buttons.at(-1);if(event.shiftKey&&document.activeElement===first){event.preventDefault();last.focus();}else if(!event.shiftKey&&document.activeElement===last){event.preventDefault();first.focus();}}return;}if(event.key==='Enter'&&['sf-hour','sf-minute'].includes(event.target.id)){event.preventDefault();if(readPicker())root.querySelector('[data-action="save"]')?.focus();}});
  motionPreference.addEventListener?.('change',()=>{motion.cancel();comparison.cancel();root.classList.toggle('sf-reduce-motion',settings.reducedMotion||motionPreference.matches);bracelet?.setReducedMotion(settings.reducedMotion||motionPreference.matches);updateOrbitControl(bracelet?.isAutoRotating()||false);updatePulse();});
  function pauseHiddenPlayback(){if(play.status==='playing'){cancelAnimationFrame(play.raf);play.elapsed=performance.now()-play.started;play.status='paused';updatePlayback();}}
  function showWelcome(){
    if(!welcomeVisible&&state.screen==='editor'&&state.phase==='editing'){
      welcomePickerDraft=pickerFields();readPicker();
    }
    stopTrace();pauseHiddenPlayback();welcomeVisible=true;render();startIntro();
  }
  document.addEventListener('visibilitychange',()=>{updateWallpaper();if(document.hidden){stopTrace();pauseHiddenPlayback();bracelet?.suspend();intro?.pause();motion.cancel();comparison.cancel();}else{showWelcome();}});
  if(typeof IntersectionObserver==='function'){
    new IntersectionObserver(entries=>{wallpaperVisible=entries[0].isIntersecting;updateWallpaper();if(!wallpaperVisible){stopTrace();pauseHiddenPlayback();bracelet?.suspend();intro?.pause();motion.cancel();comparison.cancel();}else{bracelet?.redraw();if(!document.hidden)intro?.resume();}},{threshold:0}).observe(root);
  }
  const appearanceTimer=setInterval(()=>{if(!root.isConnected){clearInterval(appearanceTimer);intro?.pause();motion.cancel();comparison.cancel();return;}if(!document.hidden)updateWallpaper();},60000);
  render();root.dataset.ready='true';if(welcomeVisible)startIntro();
})();
