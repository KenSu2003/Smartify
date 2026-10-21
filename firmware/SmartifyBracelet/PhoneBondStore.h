#pragma once
#include <FlashStorage.h>
#include "PhoneBond.h"
namespace smartify {
FlashStorage(phoneBondA,PhoneBond);
FlashStorage(phoneBondB,PhoneBond);
class PhoneBondStore {
public:
  void load() {
    auto a=phoneBondA.read(), b=phoneBondB.read();
    slotB_=record(b) && (!record(a) || int32_t(b.sequence-a.sequence)>0);
    saved_=slotB_?b:a;
    if(!record(saved_)) saved_=PhoneBond{};
    pending_=saved_; dirty_=failed_=authenticated_=pairing_=irkPending_=false;
  }
  bool bonded() const { return saved_.valid(); }
  bool enabled() const { return bonded() && saved_.enabled; }
  bool desiredEnabled() const { return pending_.valid() && pending_.enabled; }
  bool authenticated() const { return authenticated_; }
  bool failed() const { return failed_; }
  bool pending() const { return dirty_; }
  const PhoneBond& saved() const { return saved_; }
  void allowPairing(bool allow) { pairing_=allow && !bonded(); }
  void disconnected() { authenticated_=irkPending_=false; }
  int storeIRK(uint8_t* address,uint8_t* irk) {
    if(!pairing_ || bonded()) return 0;
    std::memcpy(peer_,address,6); std::memcpy(irk_,irk,16); irkPending_=true; return 1;
  }
  int storeLTK(uint8_t* address,uint8_t* ltk) {
    if(!pairing_ || !irkPending_ || std::memcmp(peer_,address,6)) return 0;
    pending_.set(address,irk_,ltk,false,nextSequence());
    if(!pending_.valid()) return 0;
    dirty_=authenticated_=true; failed_=pairing_=irkPending_=false; return 1;
  }
  int getLTK(uint8_t* address,uint8_t* ltk) {
    if(!bonded() || std::memcmp(address,saved_.address,6)) return 0;
    std::memcpy(ltk,saved_.ltk,16); authenticated_=true; return 1;
  }
  int getIRKs(uint8_t* count,uint8_t** types,uint8_t*** addresses,uint8_t*** keys) {
    *count=0; *types=nullptr; *addresses=nullptr; *keys=nullptr;
    if(!bonded()) return 0;
    // ArduinoBLE owns and deletes these arrays after address resolution.
    *types=new uint8_t[1]{0}; *addresses=new uint8_t*[1]; *keys=new uint8_t*[1];
    (*addresses)[0]=new uint8_t[6]; (*keys)[0]=new uint8_t[16];
    std::memcpy((*addresses)[0],saved_.address,6); std::memcpy((*keys)[0],saved_.irk,16);
    *count=1; return 1;
  }
  bool setEnabled(bool enabled) {
    if(!pending_.valid()) return false;
    if(pending_.enabled==uint8_t(enabled) && !failed_) return true;
    pending_.enabled=enabled?1:0; pending_.sequence=nextSequence(); pending_.seal();
    dirty_=true; failed_=false; return true;
  }
  void flush(bool motorActive) {
    if(!dirty_ || motorActive) return;
    auto& target=slotB_?phoneBondA:phoneBondB;
    target.write(pending_); const auto check=target.read();
    failed_=!record(check) || check.checksum!=pending_.checksum;
    dirty_=false;
    if(!failed_) { saved_=check; slotB_=!slotB_; }
  }
  bool forget() {
    // A newer tombstone wins over either older key record after a power loss.
    pending_=PhoneBond{}; pending_.magic=0x53424e31; pending_.sequence=nextSequence(); pending_.seal();
    dirty_=true; flush(false); disconnected(); pairing_=false;
    return !failed_;
  }
private:
  static bool record(const PhoneBond& b) { return b.magic==0x53424e31 && b.sequence && b.enabled<=1 && b.checksum==b.digest(); }
  uint32_t nextSequence() const { return saved_.sequence==UINT32_MAX?1:saved_.sequence+1; }
  PhoneBond saved_{},pending_{};
  uint8_t peer_[6]{},irk_[16]{};
  bool slotB_=false,dirty_=false,failed_=false,authenticated_=false,pairing_=false,irkPending_=false;
};
}
