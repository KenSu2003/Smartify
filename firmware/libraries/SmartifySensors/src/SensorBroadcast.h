#pragma once
#include <ArduinoBLE.h>
#include <utility/HCI.h>
#include "SensorEvents.h"
namespace smartify {
class SensorBroadcast {
public:
  bool begin(uint32_t source) {
    if(!source || !BLE.begin()) return false;
    uint8_t nonce[8]={}; uint64_t boot=0;
    if(HCI.leRand(nonce)!=0) { BLE.end(); return false; }
    for(uint8_t i=0;i<8;++i) boot|=uint64_t(nonce[i])<<(8*i);
    if(!boot) { BLE.end(); return false; }
    events_=SensorEvents(source,boot);
    BLE.setConnectable(false); BLE.setAdvertisingInterval(160);
    ready_=true; return publish(millis());
  }
  void press(uint32_t now) { events_.press(now); publish(now); }
  void sample(bool fire,bool sound,uint32_t now) { events_.sample(fire,sound,now); publish(now); }
  void poll(uint32_t now) { if(ready_) BLE.poll(); events_.tick(now); publish(now); }
  bool advertising() const { return advertising_; }
private:
  bool publish(uint32_t now) {
    if(!ready_) return false;
    const auto& p=events_.packet();
    if(advertising_ && p.id==sentID_ && p.kind==sentKind_) return true;
    if(!advertising_ && attempted_ && uint32_t(now-attemptAt_)<1000) return false;
    const auto bytes=p.encode();
    BLEAdvertisingData data, response;
    data.setFlags(BLEFlagsGeneralDiscoverable | BLEFlagsBREDRNotSupported);
    data.setManufacturerData(bytes.data(),bytes.size());
    char name[24]; const unsigned code=p.kind==1?2:p.kind==2?1:p.kind;
    snprintf(name,sizeof(name),"SMARTIFY-%08lX-%03u",static_cast<unsigned long>(p.source),code);
    response.setLocalName(name);
    BLE.stopAdvertise(); BLE.setAdvertisingData(data); BLE.setScanResponseData(response);
    attempted_=true; attemptAt_=now; advertising_=BLE.advertise();
    if(advertising_) { sentID_=p.id; sentKind_=p.kind; }
    return advertising_;
  }
  SensorEvents events_{0,0};
  uint32_t sentID_=0,attemptAt_=0;
  uint8_t sentKind_=255;
  bool ready_=false,advertising_=false,attempted_=false;
};
}
