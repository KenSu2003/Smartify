#pragma once
#include <ArduinoBLE.h>
#include <cstring>
#include <cstdio>
#include <utility/ATT.h>
#include "PhoneNotifications.h"
#include "AncsAppFilter.h"
namespace smartify {
class AncsClient {
public:
  BraceletAlertSettings settings;
  AncsClient() { appFilter.settings(&settings); }
  void applyPolicy() {
    if(!notifications.active()) return;
    if(notifications.activeCall() ? (!settings.callsAllowed() || settings.pendingDisablesCalls()) :
       (!settings.allowed(activeApp_) || (settings.pendingDisabledApp() && !std::strcmp(activeApp_,settings.pendingDisabledApp())))) notifications.cancel();
  }
  PhoneNotifications notifications;
  AncsAppFilter appFilter;
  bool discovering() const { return discovering_; }
  bool encrypted() const { return linked_ && handle_!=0xffff && ATT.paired(handle_); }
  bool accepts(const BLECharacteristic& characteristic) const {
    return linked_ && receiving_ && source_ && characteristic.valueLength()==8 && characteristic.value()==source_.value();
  }
  bool acceptsData(const BLECharacteristic& characteristic) const {
    return linked_ && receiving_ && data_ && characteristic.valueLength()>0 && characteristic.value()==data_.value();
  }
  void handlers(void (*notification)(BLEDevice,BLECharacteristic),void (*changed)(BLEDevice,BLECharacteristic),void (*data)(BLEDevice,BLECharacteristic)) {
    notificationHandler_=notification; changedHandler_=changed; dataHandler_=data;
  }
  void connected(BLEDevice peer) {
    peer_=peer; linked_=true;
    unsigned parts[6]{}; uint8_t address[6]{}; handle_=0xffff;
    const auto text=peer.address();
    if(std::sscanf(text.c_str(),"%2x:%2x:%2x:%2x:%2x:%2x",&parts[5],&parts[4],&parts[3],&parts[2],&parts[1],&parts[0])==6) {
      for(uint8_t i=0;i<6;++i) address[i]=uint8_t(parts[i]);
      for(uint8_t type=0;type<4 && handle_==0xffff;++type) handle_=ATT.connectionHandle(type,address);
    } attempted_=false; rediscover_=true; ready_=false;
    settings.disconnected(); notifications.beginSession(); ++generation_;
  }
  void disconnected() {
    linked_=ready_=false; invalidate();
    settings.disconnected(); notifications.endSession(); ++generation_;
  }
  void serviceChanged() {
    ready_=false; rediscover_=true; attempted_=false; ++generation_; invalidate();
    notifications.setEnabled(false);
  }
  void suspend() {
    // Invalidate in-flight discovery as well as already subscribed callbacks.
    ready_=enabled_=false; ++generation_; invalidate(); notifications.setEnabled(false);
  }
  void tick(uint32_t now,bool blocked,bool enabled,bool encrypted,bool storageError) {
    settings.tick(now); applyPolicy();
    enabled_=enabled; encrypted_=encrypted; storageError_=storageError;
    notifications.setEnabled(enabled && encrypted && !storageError);
    notifications.tick(now);
    if(!linked_ || !enabled || !encrypted || storageError) { appFilter.reset(); return; }
    if(blocked || notifications.active()) return;
    if(ready_ && !rediscover_) { serviceFilter(now); return; }
    if(attempted_ && uint32_t(now-lastAttempt_)<5000u) return;
    struct DiscoveryGuard { bool& active; explicit DiscoveryGuard(bool& flag):active(flag){active=true;} ~DiscoveryGuard(){active=false;} } guard(discovering_);
    attempted_=true; lastAttempt_=now; rediscover_=false;
    const uint32_t attempt=generation_;
    invalidate();
    // Full discovery discards ArduinoBLE's cached services after Service Changed.
    if(!peer_.discoverAttributes() || !current(attempt)) return;
    changed_=peer_.characteristic("2A05");
    if(changed_ && changed_.canSubscribe()) {
      changed_.setEventHandler(BLEUpdated,changedHandler_);
      const auto changed=changed_;
      if(!subscribe(changed) || !current(attempt)) return;
    }
    source_=peer_.characteristic("9FBF120D-6301-42D9-8C58-25E699A21DBD");
    if(!source_ || !source_.canSubscribe()) return;
    data_=peer_.characteristic("22EAC6E9-24D6-4BB5-BE44-B36ACE7C7BFB");
    control_=peer_.characteristic("69D1D8F3-45E1-49A8-9821-9BBDFDAAD9D9");
    if(!data_ || !data_.canSubscribe() || !control_ || !control_.canWrite()) return;
    data_.setEventHandler(BLEUpdated,dataHandler_);
    const auto data=data_;
    if(!subscribe(data) || !current(attempt)) return;
    // ANCS can send initial records before the subscription response arrives.
    source_.setEventHandler(BLEUpdated,notificationHandler_);
    receiving_=true;
    const auto source=source_;
    if(subscribe(source) && current(attempt)) ready_=true;
    else invalidate();
  }
  void status(uint8_t out[20]) const {
    std::memset(out,0,20); out[0]=1;
    out[1]=storageError_?5:!enabled_?0:!encrypted_?1:ready_?3:attempted_?4:2;
    out[2]=enabled_?1:0; out[3]=encrypted_?1:0;
    const uint32_t values[]={notifications.accepted(),notifications.suppressed()};
    for(uint8_t n=0;n<2;++n) for(uint8_t i=0;i<4;++i) out[4+n*4+i]=uint8_t(values[n]>>(i*8));
  }
private:
  void serviceFilter(uint32_t now) {
    uint8_t bytes[8],request[6];
    if(appFilter.take(bytes,now) && notifications.receive(bytes,8,now)) std::strcpy(activeApp_,appFilter.appIdentifier());
    if(notifications.active()) return;
    uint8_t nameRequest[258]; size_t nameSize=0;
    if(appFilter.requestName(now,nameRequest,nameSize)) {
      const uint32_t attempt=generation_;
      struct Guard { bool& value; explicit Guard(bool& v):value(v){value=true;} ~Guard(){value=false;} } guard(discovering_);
      const auto control=control_;
      const bool written=write(control,nameRequest,nameSize);
      if(!current(attempt)) return;
      if(!written) appFilter.failed();
    }
    if(appFilter.request(now,request)) {
      const uint32_t attempt=generation_;
      // ATT writes can dispatch nested notifications; apply motor output afterward.
      struct Guard { bool& value; explicit Guard(bool& v):value(v){value=true;} ~Guard(){value=false;} } guard(discovering_);
      const auto control=control_;
      const bool written=write(control,request);
      if(!current(attempt)) return;
      if(!written) appFilter.failed();
    }
    if(appFilter.take(bytes,millis()) && notifications.receive(bytes,8,millis())) std::strcpy(activeApp_,appFilter.appIdentifier());
  }
  bool write(BLECharacteristic characteristic,const uint8_t* request,size_t size=6) {
    // ArduinoBLE caps writes to MTU and narrows ATT lengths to one byte.
    // Keep the complete app ID and use its fallback instead of sending a partial command.
    const uint16_t mtu=ATT.mtu(handle_);
    if(mtu<3 || size>255 || size>size_t(mtu-3))return false;
    return characteristic.writeValue(request,size,true);
  }
  static bool subscribe(BLECharacteristic characteristic) { return characteristic.subscribe(); }
  void invalidate() {
    receiving_=false; appFilter.reset();
    if(source_) source_.setEventHandler(BLEUpdated,nullptr);
    if(changed_) changed_.setEventHandler(BLEUpdated,nullptr);
    if(data_) data_.setEventHandler(BLEUpdated,nullptr);
    source_=BLECharacteristic(); changed_=BLECharacteristic(); data_=BLECharacteristic(); control_=BLECharacteristic();
  }
  bool current(uint32_t generation) const { return linked_ && generation_==generation && ATT.connected(handle_); }
  char activeApp_[256]{};
  BLEDevice peer_;
  BLECharacteristic source_,changed_,data_,control_;
  void (*notificationHandler_)(BLEDevice,BLECharacteristic)=nullptr;
  void (*changedHandler_)(BLEDevice,BLECharacteristic)=nullptr;
  void (*dataHandler_)(BLEDevice,BLECharacteristic)=nullptr;
  bool receiving_=false,discovering_=false,linked_=false,ready_=false,rediscover_=false,attempted_=false,enabled_=false,encrypted_=false,storageError_=false;
  uint16_t handle_=0xffff;
  uint32_t generation_=0,lastAttempt_=0;
};
}
