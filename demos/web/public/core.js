(function (scope) {
  'use strict';
  const patterns = {
    doorbell: {name:'Doorbell',title:'Two short taps',segments:[150,150,150],description:'Two 150 ms taps, separated by a 150 ms pause.'},
    smoke: {name:'Fire alarm',title:'Urgent, repeating pulses',segments:[300,150,300,150,300,150],description:'300 ms pulses with 150 ms pauses. This preview plays three cycles.'},
    wake: {name:'Wake-up',title:'Long, steady pulses',segments:[500,500,500,500,500,500],description:'500 ms pulses with 500 ms pauses. This preview plays three cycles.'}
  };
  const validMinute = n => Number.isInteger(n) && n >= 0 && n < 1440;
  const validDay = n => Number.isInteger(n) && n >= 1 && n <= 7;
  function dateForOffset(day,now=Date.now()) {
    const parts=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(now));
    const d=Object.fromEntries(parts.map(p=>[p.type,p.value]));
    return new Date(Date.UTC(+d.year,+d.month-1,+d.day+day,12)).toISOString().slice(0,10);
  }
  const validDate = date => typeof date==='string' && /^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(Date.parse(date)) && new Date(date).toISOString().slice(0,10)===date;
  function createState(now=Date.now()) {
    const date=dateForOffset(1,now);
    return {version:1,screen:'home',returnScreen:'home',guideBack:'home',phase:'idle',connection:'disconnected',saved:{minute:420,day:1,date,enabled:true,confirmedAt:now-240000},draft:{minute:420,day:1,date},hasDraft:false,pendingCheck:false,pattern:'doorbell'};
  }
  function reduce(state,event,now=Date.now()) {
    const s={...state,saved:{...state.saved},draft:{...state.draft}};
    if(s.phase==='saving' && !['CONFIRMED','UNCERTAIN'].includes(event.type)) return state;
    switch(event.type) {
      case 'EDIT':
        s.returnScreen=['home','alarm','history','bracelet','devices'].includes(s.screen)?s.screen:'home';
        s.screen='editor';s.phase=s.pendingCheck?'checking':'editing';s.connection='setup';
        if(!s.hasDraft) s.draft={minute:s.saved.minute,day:s.saved.day,date:s.saved.date};
        break;
      case 'DRAFT':
        if(s.screen!=='editor'||s.phase!=='editing')return state;
        if(event.minute!==undefined){if(!validMinute(event.minute))throw Error('Invalid time');s.draft.minute=event.minute;}
        if(event.day!==undefined){if(!validDay(event.day))throw Error('Invalid date');s.draft.day=event.day;s.draft.date=dateForOffset(event.day,now);}
        if(s.draft.minute!==state.draft.minute||s.draft.date!==state.draft.date)s.hasDraft=s.draft.minute!==s.saved.minute||s.draft.date!==s.saved.date;
        break;
      case 'SAVE': if(s.screen==='editor'&&s.phase==='editing'&&s.connection==='setup'&&s.draft.date>=dateForOffset(1,now)&&s.draft.date<=dateForOffset(7,now))s.phase='saving';break;
      case 'CONFIRMED':
        if(s.phase!=='saving')return state;
        s.saved={...s.draft,enabled:true,confirmedAt:now};s.hasDraft=false;s.pendingCheck=false;s.phase='saved';break;
      case 'UNCERTAIN':
        if(s.phase!=='saving')return state;
        s.phase='uncertain';s.connection='disconnected';s.hasDraft=true;s.pendingCheck=true;break;
      case 'RECONNECT':
        if(s.phase==='uncertain'){s.phase='checking';s.connection='setup';}break;
      case 'READBACK':
        if(s.phase!=='checking')return state;
        if(!validMinute(event.record?.minute)||!validDay(event.record?.day)||!validDate(event.record?.date)){
          s.phase='uncertain';s.connection='disconnected';break;
        }
        s.saved={minute:event.record.minute,day:event.record.day,date:event.record.date,enabled:true,confirmedAt:now};
        s.pendingCheck=false;s.hasDraft=s.draft.minute!==s.saved.minute||s.draft.date!==s.saved.date;
        s.phase=s.hasDraft?'editing':'saved';break;
      case 'FINISH':
        if(s.phase!=='saved')return state;
        s.connection='disconnected';s.phase='idle';s.screen='home';break;
      case 'CANCEL':
        if(s.pendingCheck){s.phase='idle';s.connection='disconnected';s.screen='home';break;}
        s.draft={minute:s.saved.minute,day:s.saved.day,date:s.saved.date};s.hasDraft=false;s.phase='idle';s.connection='disconnected';s.screen=s.returnScreen;break;
      case 'LATER':s.phase='idle';s.connection='disconnected';s.screen='home';break;
      case 'NAV':
        if(['home','alarm','history','bracelet','alerts','devices','settings','explore'].includes(event.screen)){s.screen=event.screen;s.connection='disconnected';s.phase='idle';}break;
      case 'GUIDE':
        s.guideBack=s.screen;s.screen='guide';if(patterns[event.pattern])s.pattern=event.pattern;break;
      case 'BACK':s.screen=s.guideBack;break;
      case 'PATTERN':if(patterns[event.pattern])s.pattern=event.pattern;break;
      default:return state;
    }
    return s;
  }
  function restore(raw,now=Date.now()) {
    const s=createState(now);
    if(raw?.version!==1)return s;
    if(validMinute(raw.saved?.minute)&&validDay(raw.saved?.day)) {
      const confirmedAt=Number.isFinite(raw.saved.confirmedAt)?Math.min(raw.saved.confirmedAt,now):now;
      s.saved={minute:raw.saved.minute,day:raw.saved.day,date:validDate(raw.saved.date)?raw.saved.date:dateForOffset(raw.saved.day,confirmedAt),enabled:true,confirmedAt};
      s.draft={minute:s.saved.minute,day:s.saved.day,date:s.saved.date};
    }
    if(raw.hasDraft&&validMinute(raw.draft?.minute)&&validDay(raw.draft?.day)){s.draft={minute:raw.draft.minute,day:raw.draft.day,date:validDate(raw.draft.date)?raw.draft.date:dateForOffset(raw.draft.day,now)};s.hasDraft=true;}
    s.pendingCheck=s.hasDraft&&(raw.pendingCheck===true||raw.phase==='uncertain'||raw.phase==='checking'||raw.phase==='saving');
    if(patterns[raw.pattern])s.pattern=raw.pattern;
    return s;
  }
  const api={patterns,createState,reduce,restore,dateForOffset};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;
  else scope.SmartifyDemoCore=api;
})(globalThis);
