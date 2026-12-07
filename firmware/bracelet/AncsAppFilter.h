#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <cstring>
#include "BraceletAlertSettings.h"
namespace smartify {
// ANCS requests contain app metadata only. Notification content stays on iPhone.
class AncsAppFilter {
public:
  void settings(BraceletAlertSettings* settings) {settings_=settings;}
  void reset() {count_=0;waiting_=complete_=nameWaiting_=namePending_=false;identifier_[0]=0;}
  const char* appIdentifier() const {return identifier_;}
  bool hasPending(uint32_t id) const {
    if((waiting_ || complete_) && uid(current_.bytes.data())==id)return true;
    for(size_t i=0;i<count_;++i)if(uid(queue_[i].bytes.data())==id)return true;
    return false;
  }
  bool offer(const uint8_t* notification,uint32_t now) {
    if(!notification || count_==queue_.size())return false;
    const uint32_t id=uid(notification);
    if(hasPending(id))return false;
    std::memcpy(queue_[count_].bytes.data(),notification,8);queue_[count_++].at=now;return true;
  }
  void remove(uint32_t id) {
    if((waiting_ || complete_) && uid(current_.bytes.data())==id)current_.bytes[1]|=1;
    for(size_t i=0;i<count_;++i)if(uid(queue_[i].bytes.data())==id)queue_[i].bytes[1]|=1;
  }
  bool request(uint32_t now,uint8_t out[6]) {
    expire(now);if(waiting_ || complete_ || nameWaiting_ || !count_)return false;
    // Preserve the app identifier until its name request has been sent.
    if(namePending_)return false;
    current_=queue_[0];for(size_t i=1;i<count_;++i)queue_[i-1]=queue_[i];--count_;
    waiting_=true;requestAt_=now;position_=length_=0;identifier_[0]=0;
    if(uint32_t(now-current_.at)>=2000)current_.bytes[1]|=1;
    out[0]=0;std::memcpy(out+1,current_.bytes.data()+4,4);out[5]=0;return true;
  }
  bool requestName(uint32_t now,uint8_t out[258],size_t& size) {
    expire(now);if(!namePending_ || waiting_ || complete_ || nameWaiting_)return false;
    namePending_=false;if(!settings_ || !settings_->needsName(identifier_))return false;
    settings_->requestedName(identifier_);nameWaiting_=true;nameAt_=now;position_=length_=0;name_[0]=0;nameValid_=true;nameRemaining_=0;nameCodepoint_=nameMinimum_=0;
    size=std::strlen(identifier_)+3;out[0]=1;std::memcpy(out+1,identifier_,size-2);out[size-1]=0;return true;
  }
  void data(const uint8_t* bytes,size_t size) {
    if(!bytes || size>512)return;
    for(size_t i=0;i<size && (waiting_ || nameWaiting_);++i) {
      const uint8_t b=bytes[i];
      if(nameWaiting_) {nameByte(b);continue;}
      if(position_==0 || position_==5){if(b!=0){finish(false);break;}}
      else if(position_<5){if(b!=current_.bytes[position_+3]){finish(false);break;}}
      else if(position_==6)length_=b;
      else if(position_==7){length_|=uint16_t(b)<<8;if(!length_ || length_>255){finish(false);break;}}
      else {
        const size_t offset=position_-8;identifier_[offset]=char(b);
        if(offset+1==length_) {
          identifier_[length_]=0;
          const bool valid=alertUTF8(reinterpret_cast<const uint8_t*>(identifier_),length_);
          if(valid && settings_){settings_->observe(identifier_,"");namePending_=settings_->needsName(identifier_);}
          finish(valid && std::strcmp(identifier_,"edu.duke.smartify.prototype") && (!settings_ || settings_->forwardingAllowed(identifier_)));
        }
      }++position_;
    }
  }
  void failed() {if(waiting_)finish(false);nameWaiting_=false;}
  bool take(uint8_t out[8],uint32_t now) {
    expire(now);if(!complete_)return false;
    if(uint32_t(now-current_.at)>=2000 || (settings_ && !settings_->forwardingAllowed(identifier_)))current_.bytes[1]|=1;
    std::memcpy(out,current_.bytes.data(),8);complete_=false;return true;
  }
private:
  struct Pending {std::array<uint8_t,8> bytes{};uint32_t at=0;};
  static uint32_t uid(const uint8_t* b){return uint32_t(b[4])|uint32_t(b[5])<<8|uint32_t(b[6])<<16|uint32_t(b[7])<<24;}
  void finish(bool forward){if(!forward)current_.bytes[1]|=1;waiting_=false;complete_=true;}
  void expire(uint32_t now){if(waiting_ && uint32_t(now-requestAt_)>=2000)finish(false);if(nameWaiting_ && uint32_t(now-nameAt_)>=2000)nameWaiting_=false;}
  void nameByte(uint8_t b) {
    const size_t idLength=std::strlen(identifier_),attribute=idLength+2;
    if(position_==0){if(b!=1){nameWaiting_=false;return;}}
    else if(position_<=idLength+1){if(b!=uint8_t(identifier_[position_-1])){nameWaiting_=false;return;}}
    else if(position_==attribute){if(b){nameWaiting_=false;return;}}
    else if(position_==attribute+1)length_=b;
    else if(position_==attribute+2){length_|=uint16_t(b)<<8;if(!length_ || length_>4096){nameWaiting_=false;return;}}
    else {
      size_t offset=position_-(attribute+3);if(offset<80)name_[offset]=char(b);
      if(nameRemaining_) {
        if((b&0xc0)!=0x80)nameValid_=false;
        nameCodepoint_=(nameCodepoint_<<6)|(b&63);
        if(!--nameRemaining_ && (nameCodepoint_<nameMinimum_ || nameCodepoint_>0x10ffff || (nameCodepoint_>=0xd800 && nameCodepoint_<=0xdfff)))nameValid_=false;
      } else if(!b)nameValid_=false;
      else if(b>=0xc2 && b<=0xdf){nameRemaining_=1;nameMinimum_=0x80;nameCodepoint_=b&31;}
      else if(b>=0xe0 && b<=0xef){nameRemaining_=2;nameMinimum_=0x800;nameCodepoint_=b&15;}
      else if(b>=0xf0 && b<=0xf4){nameRemaining_=3;nameMinimum_=0x10000;nameCodepoint_=b&7;}
      else if(b>=0x80)nameValid_=false;
      if(offset+1==length_){size_t n=std::min(size_t(80),size_t(length_));while(n && !alertUTF8(reinterpret_cast<const uint8_t*>(name_),n))--n;name_[n]=0;if(settings_ && nameValid_ && !nameRemaining_)settings_->observe(identifier_,name_);nameWaiting_=false;}
    }++position_;
  }
  BraceletAlertSettings* settings_=nullptr;
  std::array<Pending,8> queue_{};Pending current_{};
  char identifier_[256]{},name_[81]{};
  size_t count_=0,position_=0;uint16_t length_=0;uint32_t requestAt_=0,nameAt_=0,nameCodepoint_=0,nameMinimum_=0;uint8_t nameRemaining_=0;
  bool waiting_=false,complete_=false,nameWaiting_=false,namePending_=false,nameValid_=true;
};
}
