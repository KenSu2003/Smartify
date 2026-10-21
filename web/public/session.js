(function(scope){
  'use strict';
  const sources={calls:{name:'Calls',icon:'phone'},messages:{name:'Messages',icon:'message-circle'},whatsapp:{name:'WhatsApp',icon:'message-square'},mail:{name:'Mail',icon:'mail'},doorbell:{name:'Doorbell',icon:'bell'},sound:{name:'Sound',icon:'audio-lines'},fire:{name:'Fire alarm',icon:'flame'},alarm:{name:'Alarm',icon:'alarm-clock'}};
  const defaults=()=>Object.fromEntries(Object.keys(sources).map(key=>[key,true]));
  const rules=raw=>Object.fromEntries(Object.keys(sources).map(key=>[key,typeof raw?.[key]==='boolean'?raw[key]:true]));
  const pending=s=>Object.keys(sources).some(key=>s.desired[key]!==s.confirmed[key]);
  const settingsStatus=s=>pending(s)?s.connection==='connected'?'Saving…':'Queued for connection':s.confirmedAt?'Saved':'Ready';
  function mergeHistory(previous,events,now){
    const items=new Map();
    for(const e of [...previous,...(Array.isArray(events)?events:[])]){
      if(!e||typeof e.id!=='string'||!e.id.length||e.id.length>100||!Object.hasOwn(sources,e.kind)||!Number.isFinite(e.at)||e.at<0||e.at>now)continue;
      if(!items.has(e.id))items.set(e.id,{id:e.id,kind:e.kind,at:e.at});
    }
    return [...items.values()].sort((a,b)=>b.at-a.at).slice(0,100);
  }
  function createState(now=Date.now()){
    return {version:1,connection:'disconnected',token:0,devices:[],selected:null,desired:defaults(),confirmed:defaults(),revision:0,confirmedAt:null,checkedAt:null,sequence:0,result:'',history:[{id:'sample:3',kind:'doorbell',at:now-240000},{id:'sample:2',kind:'messages',at:now-1920000},{id:'sample:1',kind:'alarm',at:now-5400000}]};
  }
  function restore(raw,now=Date.now()){
    const s=createState(now);if(raw?.version!==1)return s;
    s.desired=rules(raw.desired);s.confirmed=rules(raw.confirmed);s.history=mergeHistory([],raw.history,now);
    for(const field of ['checkedAt','confirmedAt'])if(Number.isFinite(raw[field])&&raw[field]>=0)s[field]=Math.min(raw[field],now);
    if(Number.isSafeInteger(raw.sequence)&&raw.sequence>=0)s.sequence=raw.sequence;
    return s;
  }
  function reduce(state,event,now=Date.now()){
    const s={...state};
    switch(event.type){
      case 'SCAN':
        if(s.connection==='connected')return state;
        s.connection='scanning';s.token++;s.devices=[];s.selected=null;s.result='Looking for a simulated bracelet…';break;
      case 'FOUND':
        if(event.token!==s.token||s.connection!=='scanning')return state;
        s.connection='disconnected';s.devices=[{id:'demo-bracelet',name:'Smartify Bracelet',signal:'Nearby · simulated'}];s.result='1 simulated bracelet found';break;
      case 'SELECT':
        if(s.connection!=='disconnected'||!s.devices.some(d=>d.id===event.id))return state;
        s.selected=event.id;s.result='Bracelet selected';break;
      case 'CONNECT':
        if(s.connection!=='disconnected'||!s.devices.some(d=>d.id===s.selected))return state;
        s.connection='connecting';s.token++;s.result='Connecting to the simulated bracelet…';break;
      case 'CONNECTED':
        if(event.token!==s.token||s.connection!=='connecting')return state;
        s.connection='connected';s.result='Simulated bracelet connected';break;
      case 'DISCONNECT':s.connection='disconnected';s.token++;s.result='Disconnected · history is available offline';break;
      case 'SET_RULE':
        if(!Object.hasOwn(sources,event.key)||typeof event.enabled!=='boolean')return state;
        s.desired={...s.desired,[event.key]:event.enabled};s.revision++;break;
      case 'RULES_CONFIRMED':
        if(s.connection!=='connected'||event.token!==s.token||event.revision!==s.revision)return state;
        s.confirmed={...s.desired};s.confirmedAt=now;break;
      case 'SYNC':
        if(s.connection!=='connected'||event.token!==s.token)return state;
        s.history=mergeHistory(s.history,event.events,now);s.checkedAt=now;s.result='History refreshed · no duplicate events';break;
      case 'DEMO_EVENT':
        if(s.connection!=='connected'||!Object.hasOwn(sources,event.kind))return state;
        if(!s.confirmed[event.kind]){s.result=sources[event.kind].name+' is off';break;}
        s.sequence++;s.history=mergeHistory(s.history,[{id:'demo:'+s.sequence,kind:event.kind,at:now}],now);s.result=sources[event.kind].name+' simulated';break;
      case 'VIBRATE':
        if(s.connection!=='connected')return state;
        s.result='Vibration test confirmed · simulated';break;
      default:return state;
    }
    return s;
  }
  const api={sources,createState,restore,reduce,settingsStatus,pending};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifySession=api;
})(globalThis);
