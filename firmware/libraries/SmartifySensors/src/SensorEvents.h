#pragma once
#include "SensorPacket.h"
namespace smartify {
class SensorEvents {
public:
  SensorEvents(uint32_t source,uint64_t boot):packet_{0,source,boot,0} {}
  const SensorPacket& packet() const { return packet_; }
  void press(uint32_t now) { emit(1,now); }
  void tick(uint32_t now) { if(packet_.kind && uint32_t(now-last_)>=5000) packet_.kind=0; }
  void sample(bool fire,bool sound,uint32_t now) {
    if(fire) {
      if(!fire_) emit(2,now);
      fire_=true; sound_=false; fireAt_=now; last_=now;
    }
    if(fire_ && uint32_t(now-fireAt_)<5000) return;
    fire_=false;
    if(sound) {
      if(!sound_) emit(3,now);
      sound_=true; soundAt_=now; last_=now;
    }
    if(sound_ && uint32_t(now-soundAt_)>=5000) sound_=false;
    tick(now);
  }
private:
  void emit(uint8_t kind,uint32_t now) {
    if(packet_.id==UINT32_MAX) { packet_.kind=0; return; }
    ++packet_.id; packet_.kind=kind; last_=now;
  }
  SensorPacket packet_;
  uint32_t last_=0,fireAt_=0,soundAt_=0;
  bool fire_=false,sound_=false;
};
}
