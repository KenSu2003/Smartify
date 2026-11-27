(function(scope){
  'use strict';
  // Source-backed roles; geometry and timing in the explainer are illustrative.
  const parts={
    shell:{name:'Enclosure',short:'Shell',description:'Holds the electronics together and separates them from the wrist.',detail:'Concept enclosure. Dimensions will follow the hardware layout.',evidence:'Illustrative'},
    controller:{name:'Arduino Nano 33 IoT',short:'Controller',description:'Runs the test program and tells the haptic driver which effect to play.',detail:'The long board, dual headers, USB connector and radio shield follow the prototype video and Arduino reference. A4 / SDA, A5 / SCL and GND are documented. This model references the original motor-test prototype. Phone BLE support is in the integration firmware.',evidence:'Code + video'},
    driver:{name:'DRV2605L',short:'Haptic driver',description:'Turns a controller command into a motor-driving effect.',detail:'The current code uses internal-trigger mode, effect 14 and the ERM library. The test checks I²C address 0x5A.',evidence:'Code reviewed'},
    motor:{name:'Vibration motor',short:'Motor',description:'Produces the tactile feedback felt at the wrist.',detail:'The October 14 video shows a separate coin-style motor with two leads. The code selects ERM mode. Confirm the motor part number and terminals with the hardware team, then measure the waveform.',evidence:'Code + video'},
    battery:{name:'LiPo battery',short:'Battery',description:'Stores the energy used when the bracelet is unplugged.',detail:'The video shows a silver pouch cell with yellow protective edges and red/black leads. The label specifies 3.7 V and 2000 mAh. Capacity and runtime still need testing. The prototype battery sits outside the breadboard.',evidence:'Prototype video'},
    power:{name:'Power module',short:'Power',description:'Provides the bracelet with a usable supply from its battery.',detail:'The video shows a separate blue module with a white battery connector and USB socket. The model approximates its shape. Confirm the replacement module’s model, pins and supply route with the hardware team.',evidence:'Part to confirm'},
    strap:{name:'Wrist strap',short:'Strap',description:'Keeps the bracelet against the wrist for tactile feedback.',detail:'Concept strap. Dimensions and component placement will follow the hardware layout.',evidence:'Illustrative'}
  };
  const steps=[
    {part:'controller',label:'Controller sends a command',connection:'control',copy:'The program selects a haptic effect and sends an I²C command.'},
    {part:'driver',label:'Driver starts the effect',connection:'drive',copy:'The DRV2605L converts that command into motor drive.'},
    {part:'motor',label:'Motor creates the vibration',connection:'drive',copy:'The motor produces vibration. Animation timing illustrates the signal sequence.'}
  ];
  function traceAt(elapsed){const t=Math.max(0,Number.isFinite(elapsed)?elapsed:0),index=t<700?0:t<1400?1:2;return {...steps[index],index,done:t>=2400};}
  // These links describe signal flow between components.
  const links=[
    {id:'battery',from:'battery',to:'power',label:'Battery → Power',documented:false},
    {id:'supply',from:'power',to:'controller',label:'Power → Controller',documented:false},
    {id:'control',from:'controller',to:'driver',label:'Controller → Driver · I²C',documented:true},
    {id:'drive',from:'driver',to:'motor',label:'Driver → Motor',documented:false}
  ];
  const pins=[{from:'A4 / SDA',to:'SDA'},{from:'A5 / SCL',to:'SCL'},{from:'GND',to:'GND'}];
  function activeLinks(part){return links.filter(link=>link.from===part||link.to===part).map(link=>link.id);}
  function routeLabel(part){return part==='driver'?'Controller → Driver → Motor':part==='power'?'Battery → Power → Controller':part==='controller'?'Power → Controller → Driver':links.find(link=>link.from===part||link.to===part)?.label||'No electrical connection';}
  const api={parts,links,pins,traceAt,activeLinks,routeLabel};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else scope.SmartifyHardware=api;
})(globalThis);
