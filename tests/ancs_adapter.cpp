#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cassert>
#include <cstdio>
uint32_t testNow=0;
SlowSerial Serial;
FakeWire Wire;
FakeBLE BLE;
FakeHCI HCI;
bool flashFails=false;
std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged,fakeData,fakeControl;
void (*duringSubscribe)()=nullptr;
void (*duringPaired)()=nullptr;
void (*duringDiscovery)()=nullptr;
static void notification(uint32_t uid,uint8_t category,uint8_t event=0,uint8_t flags=0) {
 auto& r=*fakeSource; r.length=8;
 r.data={{event,flags,category,1,uint8_t(uid),uint8_t(uid>>8),uint8_t(uid>>16),uint8_t(uid>>24)}};
 if(r.handler) r.handler(BLEDevice{},BLECharacteristic(fakeSource));
}
static void appIdentity(uint8_t uid,const char* app) {
 const size_t length=std::strlen(app); uint8_t bytes[64]={0,uid,0,0,0,0,uint8_t(length),0};
 std::memcpy(bytes+8,app,length);
 for(size_t i=0;i<length+8;i+=20) {
  const auto count=std::min(size_t(20),length+8-i); std::memcpy(fakeData->data.data(),bytes+i,count); fakeData->length=count;
  if(fakeData->handler) fakeData->handler(BLEDevice{},BLECharacteristic(fakeData));
 }
}
static void control(bool enabled,size_t length=20) {
 uint8_t bytes[21]={1,uint8_t(enabled)}; phoneControlCharacteristic.writeValue(bytes,length);
 onPhoneControl(BLEDevice{},phoneControlCharacteristic);
}
int main() {
 radioReady=identityReady=motorReady=true; sourceID=123; bootSession=9;
 phone=smartify::PhoneLink(true,true); phoneBond.load();
 ancs.handlers(onPhoneNotification,onPhoneServiceChanged,onPhoneData);
 openSetup(); BLE.linked=true; onConnect(BLEDevice{});
 control(true); assert(!phoneMode); // Unencrypted writes cannot opt in.
 uint8_t addr[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2};
 assert(storePhoneIRK(addr,irk)); assert(storePhoneLTK(addr,ltk)); BLE.encrypted=true;
 control(true,19); assert(!phoneMode);
 control(true,21); assert(!phoneMode);
 motorReady=false; control(true); assert(!phoneMode); motorReady=true;
 control(true); assert(phoneMode);
 fakeSource=std::make_shared<RemoteCharacteristic>(); fakeChanged=std::make_shared<RemoteCharacteristic>();
 fakeData=std::make_shared<RemoteCharacteristic>(); fakeControl=std::make_shared<RemoteCharacteristic>();
 duringSubscribe=[] { if(fakeSource->subscriptions) { notification(1,6); assert(haptic.transitions.empty()); testNow+=50; } };
 loop(); duringSubscribe=nullptr;
 assert(phoneStatusCharacteristic.data[1]==3); assert(ancs.notifications.accepted()==0);
 fakeControl->onWrite=[](const uint8_t* b,size_t n) { assert(n==6 && b[0]==0 && b[5]==0); appIdentity(b[1],"com.apple.MobileSMS"); };
 loop(); assert(ancs.notifications.accepted()==1);
 assert(haptic.transitions.back().second);
 testNow=100;
 duringPaired=[] { notification(99,6); };
 notification(2,1); assert(ancs.notifications.activeUID()==2);
 duringPaired=nullptr; assert(ancs.notifications.accepted()==2);
 notification(2,1); assert(ancs.notifications.accepted()==2);
 notification(2,1,2); assert(!ancs.notifications.active() && !motorWasOn);
 testNow=200; notification(3,1); setHouseholdPriority(true); assert(!motorWasOn);
 notification(4,1); setHouseholdPriority(false); notification(4,1); assert(!motorWasOn);
 testNow=300; notification(5,1); control(false); assert(!motorWasOn);
 loop(); assert(phoneStatusCharacteristic.data[1]==0 && !phoneBond.enabled());
 control(true); loop(); assert(phoneStatusCharacteristic.data[1]==3);
 testNow=1000; notification(6,1); onPhoneServiceChanged(BLEDevice{},BLECharacteristic(fakeChanged)); assert(!motorWasOn);
 const auto acceptedBeforeDiscovery=ancs.notifications.accepted();
 duringDiscovery=[] { notification(77,1); };
 loop(); duringDiscovery=nullptr;
 assert(ancs.notifications.accepted()==acceptedBeforeDiscovery); // The invalidated source cannot start another call.
 assert(BLE.discoveries==2 && phoneStatusCharacteristic.data[1]==3);
 testNow=1200; notification(6,1); assert(!motorWasOn); // Rediscovery retains duplicate IDs.
 BLE.linked=false; onDisconnect(BLEDevice{}); loop();
 assert(BLE.advertising && phone.mode()==smartify::Mode::phone && !motorWasOn);
 BLE.linked=true; assert(getPhoneLTK(addr,ltk)); onConnect(BLEDevice{}); loop();
 assert(phoneStatusCharacteristic.data[1]==3);
 testNow=61000; loop(); assert(phone.connected());
 const auto beforeEcho=ancs.notifications.accepted();
 notification(110,6); assert(!motorWasOn);
 fakeControl->onWrite=[](const uint8_t* b,size_t) { appIdentity(b[1],"edu.duke.smartify.prototype"); };
 loop(); assert(!motorWasOn && ancs.notifications.accepted()==beforeEcho);
 notification(111,6);
 fakeControl->onWrite=[](const uint8_t* b,size_t) { appIdentity(b[1],"com.apple.MobileSMS"); };
 loop(); assert(motorWasOn && ancs.notifications.accepted()==beforeEcho+1);
 testNow+=6000; loop(); notification(112,6);
 fakeControl->onWrite=[](const uint8_t* b,size_t) {
   notification(113,1); assert(!motorWasOn); // ATT write callbacks defer I2C output.
   appIdentity(b[1],"com.apple.MobileSMS");
 };
 loop(); assert(motorWasOn && ancs.notifications.activeUID()==113);
 notification(113,1,2); assert(!motorWasOn);
 testNow+=6000; notification(114,6);
 fakeControl->onWrite=[](const uint8_t* b,size_t) { control(false); appIdentity(b[1],"com.apple.MobileSMS"); };
 loop(); assert(!motorWasOn && !phoneMode);
 std::puts("PASS: production ANCS pairing, control validation, early notifications, priority, disable, rediscovery and reconnect");
}
