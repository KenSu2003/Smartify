#pragma once
#include <SensorPacket.h>
#include <cstring>
namespace smartify {
// Discovery callbacks copy events here; the loop owns motor and journal updates.
class SensorInbox {
public:
  void offer(const uint8_t* bytes,size_t size,const char* name,uint32_t now,uint64_t receiverBoot) {
    SensorPacket p{};
    if(size) {
      if(!SensorPacket::decode(bytes,size,p)) return;
      auto& entry=source(p.source,now); entry.numbered=true; entry.last=now;
      if(p.kind) enqueue(p,now);
      return;
    }
    if(!name || std::strlen(name)!=21 || std::strncmp(name,"SMARTIFY-",9) || name[17]!='-' || name[18]!='0' || name[19]!='0' || name[20]<'0' || name[20]>'3') return;
    uint32_t id=0;
    for(uint8_t i=9;i<17;++i) {
      const char c=name[i]; int value=c>='0' && c<='9'?c-'0':c>='A' && c<='F'?c-'A'+10:c>='a' && c<='f'?c-'a'+10:-1;
      if(value<0) return;
      id=(id<<4)|uint32_t(value);
    }
    if(!id || !receiverBoot) return;
    auto& entry=source(id,now);
    if(entry.numbered && uint32_t(now-entry.last)<10000) return;
    const uint8_t code=uint8_t(name[20]-'0');
    const bool edge=entry.code!=code || uint32_t(now-entry.last)>=10000;
    entry.numbered=false; entry.last=now; entry.code=code;
    if(!code || !edge || sequence_==UINT32_MAX) return;
    p={uint8_t(code==1?2:code==2?1:3),id,receiverBoot,++sequence_}; enqueue(p,now);
  }
  bool take(SensorPacket& p,uint32_t* receivedAt=nullptr) {
    if(!count_) return false;
    p=queue_[0].packet; if(receivedAt) *receivedAt=queue_[0].at; for(size_t i=1;i<count_;++i) queue_[i-1]=queue_[i]; --count_; return true;
  }
  uint32_t dropped() const { return dropped_; }
private:
  struct Source { uint32_t id=0,last=0; uint8_t code=0; bool numbered=false; };
  Source& source(uint32_t id,uint32_t now) {
    Source* slot=&sources_[0];
    for(auto& s:sources_) {
      if(s.id==id) return s;
      if(!s.id || (slot->id && uint32_t(now-s.last)>uint32_t(now-slot->last))) slot=&s;
    }
    *slot=Source{}; slot->id=id; return *slot;
  }
  struct Delivery { SensorPacket packet{}; uint32_t at=0; };
  void enqueue(const SensorPacket& p,uint32_t now) {
    for(size_t i=0;i<count_;++i) if(queue_[i].packet.source==p.source && queue_[i].packet.boot==p.boot && queue_[i].packet.id==p.id) return;
    if(count_<queue_.size()) { queue_[count_].packet=p; queue_[count_++].at=now; }
    else { ++dropped_; if(p.kind==2) for(auto& e:queue_) if(e.packet.kind!=2) { e.packet=p; e.at=now; break; } }
  }
  std::array<Source,16> sources_{};
  std::array<Delivery,16> queue_{};
  size_t count_=0;
  uint32_t sequence_=0,dropped_=0;
};
}
