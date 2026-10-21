#pragma once
#include <SensorPacket.h>
#include "EventJournal.h"
namespace smartify {
class HouseholdAlerts {
public:
  explicit HouseholdAlerts(EventJournal& journal):journal_(journal) {}
  void setAllowedSources(uint8_t mask) {
    allowedSources_=mask&7;
    if(active_ && !allowed(current_.packet.kind))finish(2);
    for(size_t i=0;i<count_;) {
      if(!allowed(queue_[i].packet.kind)){record(queue_[i],0);remove(i);}else ++i;
    }
  }
  bool receive(const SensorPacket& p,uint64_t now,bool motorReady,uint64_t receivedAt=UINT64_MAX) {
    if(!p.valid() || !p.kind || !accept(p)) return false;
    tick(now);
    Pending incoming{p,receivedAt==UINT64_MAX?now:receivedAt};
    if(!allowed(p.kind) || !motorReady || now-incoming.at>=10000) { record(incoming,0); return true; }
    if(!active_) start(incoming,now);
    else if(priority(p.kind)>priority(current_.packet.kind)) { finish(2); start(incoming,now); }
    else if(count_<queue_.size()) queue_[count_++]=incoming;
    else record(incoming,0);
    return true;
  }
  void tick(uint64_t now) {
    if(active_ && now-start_>=5000) finish(1);
    if(!active_) {
      for(size_t i=0;i<count_;) {
        if(now-queue_[i].at>=10000) { record(queue_[i],0); remove(i); } else ++i;
      }
      if(count_) {
        size_t best=0;
        for(size_t i=1;i<count_;++i) if(priority(queue_[i].packet.kind)>priority(queue_[best].packet.kind)) best=i;
        const auto next=queue_[best]; remove(best); start(next,now);
      }
    }
    if(!active_) { motor_=false; return; }
    const uint32_t period=current_.packet.kind==1?300:current_.packet.kind==2?150:600;
    const uint64_t elapsed=now-start_;
    const uint32_t cycle=uint32_t(elapsed/period);
    const bool on=elapsed%period<period/2;
    if(on && (!motor_ || cycle!=cycle_)) ++trigger_;
    motor_=on; cycle_=cycle;
  }
  bool active() const { return active_; }
  bool motorOn() const { return motor_; }
  uint32_t motorTrigger() const { return trigger_; }
  uint8_t kind() const { return active_?current_.packet.kind:0; }
private:
  struct Pending { SensorPacket packet{}; uint64_t at=0; Pending()=default; Pending(SensorPacket p,uint64_t t):packet(p),at(t) {} };
  struct Session { uint32_t source=0,id=0; uint64_t boot=0,used=0; };
  bool accept(const SensorPacket& p) {
    Session* slot=&sessions_[0];
    for(auto& s:sessions_) {
      if(s.source==p.source && s.boot==p.boot) {
        if(p.id<=s.id) return false;
        s.id=p.id; s.used=++use_; return true;
      }
      if(s.used<slot->used) slot=&s;
    }
    slot->source=p.source; slot->boot=p.boot; slot->id=p.id; slot->used=++use_; return true;
  }
  bool allowed(uint8_t kind) const {return (allowedSources_ & (kind==1?1:kind==2?4:2))!=0;}
  static uint8_t priority(uint8_t kind) { return kind==2?3:kind==1?2:1; }
  void record(const Pending& e,uint8_t outcome) { journal_.record(e.packet.source,e.packet.boot,e.packet.id,e.packet.kind,outcome,e.at); }
  void finish(uint8_t outcome) { record(current_,outcome); active_=motor_=false; }
  void start(const Pending& e,uint64_t now) { current_=e; start_=now; cycle_=0; active_=motor_=true; ++trigger_; }
  void remove(size_t i) { for(size_t j=i+1;j<count_;++j) queue_[j-1]=queue_[j]; --count_; }
  EventJournal& journal_;
  std::array<Session,16> sessions_{};
  std::array<Pending,4> queue_{};
  Pending current_{};
  size_t count_=0;
  uint64_t use_=0,start_=0;
  uint32_t cycle_=0,trigger_=0;
  uint8_t allowedSources_=7;
  bool active_=false,motor_=false;
};
}
