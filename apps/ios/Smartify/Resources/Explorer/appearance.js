(function(scope){
  'use strict';
  const scenes={morning:'Morning',day:'Daylight',dusk:'Dusk',night:'Night'};
  const normalizeMode=value=>value==='auto'||Object.hasOwn(scenes,value)?value:'auto';
  function resolveAppearance(preference,now=new Date()){
    const mode=normalizeMode(preference);
    if(mode!=='auto')return {mode,phase:mode,from:mode,to:mode,mix:1};
    const minute=now.getHours()*60+now.getMinutes()+now.getSeconds()/60;
    const transitions=[
      {start:300,from:'night',to:'morning'},
      {start:480,from:'morning',to:'day'},
      {start:1020,from:'day',to:'dusk'},
      {start:1200,from:'dusk',to:'night'}
    ];
    let settled='night';
    for(const transition of transitions){
      if(minute<transition.start)break;
      if(minute<transition.start+60){
        const t=(minute-transition.start)/60;
        return {mode,phase:t<.5?transition.from:transition.to,from:transition.from,to:transition.to,mix:t*t*(3-2*t)};
      }
      settled=transition.to;
    }
    return {mode,phase:settled,from:settled,to:settled,mix:1};
  }
  const api={scenes,normalizeMode,resolveAppearance};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;
  else scope.SmartifyAppearance=api;
})(globalThis);
