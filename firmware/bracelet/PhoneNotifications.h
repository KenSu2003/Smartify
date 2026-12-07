#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
namespace smartify {
class PhoneNotifications {
public:
  void beginSession() { count_=nextSlot_=0; accepted_=suppressed_=0; burst_=false; linked_=true; stop(); }
  void endSession() { linked_=false; stop(); }
  void setPreviewActive(bool active) { preview_=active; }
  void setEnabled(bool enabled) { enabled_=enabled; if(!enabled) stop(); }
  void setPriorityAlert(bool active) { priority_=active; if(active) stop(); }
  bool receive(const uint8_t* bytes,size_t size,uint32_t now) {
    tick(now);
    if(!linked_ || !bytes || size!=8 || bytes[0]>2 || bytes[2]>11 || (bytes[1]&0xe0)) return false;
    const uint32_t uid=uint32_t(bytes[4]) | uint32_t(bytes[5])<<8 | uint32_t(bytes[6])<<16 | uint32_t(bytes[7])<<24;
    bool known=false;
    for(size_t i=0;i<count_;++i) if(ids_[i]==uid) { known=true; break; }
    if(bytes[0]==2 && active_ && uid==uid_) stop();
    if(known) { suppress(); return false; }
    if(count_<ids_.size()) ids_[count_++]=uid;
    else { ids_[nextSlot_]=uid; nextSlot_=(nextSlot_+1)%ids_.size(); }
    if(!enabled_ || priority_ || bytes[0]!=0 || (bytes[1]&5)) { suppress(); return false; }
    const bool call=bytes[2]==1;
    if(!call && (preview_ || active_ || (burst_ && uint32_t(now-lastOrdinary_)<5000u))) { suppress(); return false; }
    // A call interrupts an ordinary alert; another active call is coalesced.
    if(call && active_ && call_) { suppress(); return false; }
    if(!call) { burst_=true; lastOrdinary_=now; }
    uid_=uid; call_=call; start_=now; cycle_=0; active_=motor_=true; ++trigger_;
    if(accepted_!=UINT32_MAX) ++accepted_;
    return true;
  }
  void tick(uint32_t now) {
    if(!active_) { motor_=false; return; }
    const uint32_t elapsed=now-start_, period=call_?300u:600u;
    if(elapsed>=(call_?5000u:1200u)) { stop(); return; }
    const uint32_t cycle=elapsed/period;
    const bool on=elapsed%period<period/2;
    if(on && (!motor_ || cycle!=cycle_)) ++trigger_;
    motor_=on; cycle_=cycle;
  }
  bool hasSeen(uint32_t uid) const { for(size_t i=0;i<count_;++i) if(ids_[i]==uid) return true; return false; }
  void cancel() { stop(); }
  bool activeCall() const { return active_ && call_; }
  bool active() const { return active_; }
  bool motorOn() const { return motor_; }
  uint32_t motorTrigger() const { return trigger_; }
  uint32_t activeUID() const { return uid_; }
  uint32_t accepted() const { return accepted_; }
  uint32_t suppressed() const { return suppressed_; }
private:
  void stop() { active_=motor_=false; }
  void suppress() { if(suppressed_!=UINT32_MAX) ++suppressed_; }
  std::array<uint32_t,128> ids_{};
  size_t count_=0,nextSlot_=0;
  bool preview_=false,enabled_=false,linked_=false,priority_=false,active_=false,motor_=false,call_=false,burst_=false;
  uint32_t uid_=0,start_=0,cycle_=0,trigger_=0,lastOrdinary_=0,accepted_=0,suppressed_=0;
};
}
