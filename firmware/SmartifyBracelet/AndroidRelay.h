#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include "PhoneBondStore.h"
#include "PhoneNotifications.h"
namespace smartify {
// Android applies app rules locally and forwards only a kind and session UID.
class AndroidRelay {
public:
  explicit AndroidRelay(PhoneBondStore& bond):bond_(bond) { reset(); }
  PhoneNotifications notifications;
  void connected() { reset(); notifications.beginSession(); notifications.setEnabled(false); }
  void disconnected() { reset(); notifications.beginSession(); notifications.endSession(); }
  bool ownsSession() const { return owned_; }
  bool enabled() const { return enabled_; }
  const std::array<uint8_t,20>& result() const { return result_; }
  void applyPolicy(bool callsAllowed) { if(!callsAllowed && notifications.activeCall()) notifications.cancel(); }
  void control(const uint8_t* bytes,size_t size,uint32_t now,bool authorized,bool motorReady,bool callsAllowed) {
    const uint8_t op=bytes && size>1?bytes[1]:0;
    const uint32_t id=bytes && size>=6?read32(bytes+2):0;
    if(!authorized) { result_=reply(op,id,4); return; }
    if(!bytes || size!=20 || !id) { result_=reply(op,id,1); return; }
    for(const auto& entry:cache_) if(entry.id==id) {
      result_=std::memcmp(bytes,entry.command.data(),20)?reply(op,id,1):entry.result; return;
    }
    if(id<=highestID_) { result_=reply(op,id,1); return; }
    highestID_=id;
    uint8_t status=0;
    if(bytes[0]!=1) status=1;
    else if(op<1 || op>4) status=6;
    else if(!valid(bytes)) status=1;
    else if(pendingID_) status=2;
    else if(op<=2) {
      if(op==1 && !motorReady) status=6;
      else if(!bond_.setEnabled(op==1)) status=4;
      else {
        owned_=true; enabled_=false; notifications.setEnabled(false);
        pendingID_=id; pendingEnable_=op==1; status=5;
      }
    } else if(!enabled_) status=4;
    else if(!motorReady) status=6;
    else {
      uint8_t event[8]={uint8_t(op==4?2:0),uint8_t(bytes[6]==1 && !callsAllowed?1:0),uint8_t(bytes[6]==1?1:6),1,0,0,0,0};
      std::memcpy(event+4,bytes+7,4);
      notifications.receive(event,8,now);
    }
    result_=reply(op,id,status);
    // A Pending request must survive unrelated BUSY responses until flash completes.
    while(cache_[nextSlot_].id && cache_[nextSlot_].id==pendingID_) nextSlot_=(nextSlot_+1)%cache_.size();
    auto& entry=cache_[nextSlot_]; entry.id=id;
    std::memcpy(entry.command.data(),bytes,20); entry.result=result_;
    nextSlot_=(nextSlot_+1)%cache_.size();
  }
  bool persisted() {
    if(!pendingID_ || bond_.pending()) return false;
    const bool saved=!bond_.failed() && bond_.enabled()==pendingEnable_;
    enabled_=saved && pendingEnable_; notifications.setEnabled(enabled_);
    for(auto& entry:cache_) if(entry.id==pendingID_) {
      entry.result=reply(entry.command[1],pendingID_,saved?0:3); result_=entry.result; break;
    }
    pendingID_=0; return true;
  }
private:
  struct Entry { uint32_t id=0; std::array<uint8_t,20> command{},result{}; };
  static uint32_t read32(const uint8_t* b) { return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24; }
  static bool valid(const uint8_t* b) {
    if(b[1]<=2) { for(uint8_t i=6;i<20;++i) if(b[i]) return false; }
    else {
      if((b[6]!=1 && b[6]!=2) || !read32(b+7)) return false;
      for(uint8_t i=11;i<20;++i) if(b[i]) return false;
    }
    return true;
  }
  std::array<uint8_t,20> reply(uint8_t op,uint32_t id,uint8_t status) const {
    std::array<uint8_t,20> b{};b[0]=1;b[1]=op;b[6]=status;b[7]=enabled_?1:0;
    const uint32_t values[]={id,notifications.accepted(),notifications.suppressed()};
    const uint8_t offsets[]={2,8,12};
    for(uint8_t n=0;n<3;++n) for(uint8_t i=0;i<4;++i) b[offsets[n]+i]=uint8_t(values[n]>>(8*i));
    return b;
  }
  void reset() {
    owned_=enabled_=pendingEnable_=false; highestID_=pendingID_=0; nextSlot_=0;
    for(auto& entry:cache_) entry=Entry{};
    result_.fill(0); result_[0]=1;
  }
  PhoneBondStore& bond_;
  std::array<Entry,8> cache_{};
  std::array<uint8_t,20> result_{};
  uint32_t highestID_=0,pendingID_=0;
  size_t nextSlot_=0;
  bool owned_=false,enabled_=false,pendingEnable_=false;
};
}
