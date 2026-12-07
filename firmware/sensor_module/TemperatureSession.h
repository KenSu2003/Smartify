#pragma once
#include <cstdint>
namespace smartify { namespace temperature {
class TemperatureSession {
public:
  void connected(uint32_t now,bool bonded) { pending_=advertised(now,0);start_=now;limit_=bonded?10000:90000;active_=true; }
  void observed(uint8_t code) { if(active_ && code>pending_ && code<=3)pending_=code; }
  bool expired(uint32_t now) const { return active_ && now-start_>=limit_; }
  uint8_t disconnected(uint32_t now=0) {
    const uint8_t saved=pending_;pending_=0;active_=false;
    if(saved) { retained_=saved;retainedAt_=now; }
    return saved;
  }
  static uint8_t winner(bool fire,bool hot,bool loud) { return fire?3:hot?2:loud?1:0; }
  uint8_t advertised(uint32_t now,uint8_t current) const { return retained_>current && now-retainedAt_<5000 ? retained_:current; }
private:
  uint32_t start_=0,limit_=0,retainedAt_=0;uint8_t pending_=0,retained_=0;bool active_=false;
};
}}
