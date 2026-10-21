#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <cstring>
namespace smartify {
// Query only AppIdentifier; notification titles and message contents stay on iPhone.
class AncsAppFilter {
public:
  void reset() { count_=0; waiting_=complete_=false; }
  bool offer(const uint8_t* notification,uint32_t now) {
    if(!notification || count_==queue_.size()) return false;
    const uint32_t id=uid(notification);
    if((waiting_ || complete_) && uid(current_.bytes.data())==id) return false;
    for(size_t i=0;i<count_;++i) if(uid(queue_[i].bytes.data())==id) return false;
    std::memcpy(queue_[count_].bytes.data(),notification,8); queue_[count_++].at=now; return true;
  }
  bool request(uint32_t now,uint8_t out[6]) {
    expire(now);
    if(waiting_ || complete_ || !count_) return false;
    current_=queue_[0]; for(size_t i=1;i<count_;++i) queue_[i-1]=queue_[i]; --count_;
    waiting_=true; position_=0; length_=0; own_=true;
    if(uint32_t(now-current_.at)>=2000) { finish(false); return false; }
    out[0]=0; std::memcpy(out+1,current_.bytes.data()+4,4); out[5]=0; return true;
  }
  void data(const uint8_t* bytes,size_t size) {
    if(!waiting_ || !bytes || size>512) return;
    for(size_t i=0;i<size && waiting_;++i) {
      const uint8_t b=bytes[i];
      if(position_==0 || position_==5) { if(b!=0) { finish(false); break; } }
      else if(position_<5) { if(b!=current_.bytes[position_+3]) { finish(false); break; } }
      else if(position_==6) length_=b;
      else if(position_==7) {
        length_|=uint16_t(b)<<8;
        if(!length_ || length_>255) { finish(false); break; }
        own_=length_==std::strlen(appID());
      } else {
        const size_t offset=position_-8;
        if(offset>=std::strlen(appID()) || b!=uint8_t(appID()[offset])) own_=false;
        if(offset+1==length_) finish(!own_);
      }
      ++position_;
    }
  }
  void failed() { if(waiting_) finish(false); }
  bool take(uint8_t out[8],uint32_t now) {
    expire(now);
    if(!complete_) return false;
    if(uint32_t(now-current_.at)>=2000) current_.bytes[1]|=1;
    std::memcpy(out,current_.bytes.data(),8); complete_=false; return true;
  }
private:
  static const char* appID() { return "edu.duke.smartify.prototype"; }
  struct Pending { std::array<uint8_t,8> bytes{}; uint32_t at=0; };
  static uint32_t uid(const uint8_t* b) { return uint32_t(b[4])|uint32_t(b[5])<<8|uint32_t(b[6])<<16|uint32_t(b[7])<<24; }
  void finish(bool forward) { if(!forward) current_.bytes[1]|=1; waiting_=false; complete_=true; }
  void expire(uint32_t now) { if(waiting_ && uint32_t(now-current_.at)>=2000) finish(false); }
  std::array<Pending,8> queue_{};
  Pending current_{};
  size_t count_=0,position_=0;
  uint16_t length_=0;
  bool waiting_=false,complete_=false,own_=false;
};
}
