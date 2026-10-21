// Exercise the production BLE adapter; the doubles replace radio, flash and I2C.
#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cstdio>
#include <cstdlib>
uint32_t testNow=0;SlowSerial Serial;FakeWire Wire;FakeBLE BLE;FakeHCI HCI;bool flashFails=false;
std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged,fakeData,fakeControl;
void (*duringSubscribe)()=nullptr;void (*duringPaired)()=nullptr;void (*duringDiscovery)()=nullptr;
#define CHECK(x) do {if(!(x)){std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x);std::exit(1);}}while(0)
static uint8_t address[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2};
static BLECharacteristic* relay=nullptr;
static uint32_t u32(const uint8_t* b){return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24;}
static std::array<uint8_t,20> packet(uint8_t op,uint32_t id,uint8_t kind=0,uint32_t uid=0){
 std::array<uint8_t,20> p{};p[0]=1;p[1]=op;
 for(uint8_t i=0;i<4;++i){p[2+i]=uint8_t(id>>(8*i));p[7+i]=uint8_t(uid>>(8*i));}p[6]=kind;return p;
}
static std::array<uint8_t,20> write(const uint8_t* p,size_t n){
 relay->writeValue(p,n);CHECK(relay->localHandler);relay->localHandler(BLEDevice{},*relay);
 CHECK(relay->valueLength()==20);std::array<uint8_t,20> result{};std::memcpy(result.data(),relay->value(),20);return result;
}
static std::array<uint8_t,20> send(uint8_t op,uint32_t id,uint8_t kind=0,uint32_t uid=0){auto p=packet(op,id,kind,uid);return write(p.data(),p.size());}
static void reply(uint8_t op,uint32_t id,uint8_t status,bool enabled,uint32_t accepted,uint32_t suppressed){
 const auto* b=relay->value();CHECK(b[0]==1 && b[1]==op && u32(b+2)==id && b[6]==status && b[7]==uint8_t(enabled));
 CHECK(u32(b+8)==accepted && u32(b+12)==suppressed);for(uint8_t i=16;i<20;++i)CHECK(b[i]==0);
}
static void connect(bool owner=true){BLE.linked=true;onConnect(BLEDevice{});BLE.encrypted=true;if(owner)CHECK(getPhoneLTK(address,ltk));}
static void disconnect(){BLE.linked=false;BLE.encrypted=false;onDisconnect(BLEDevice{});loop();}
int main(int argc,char** argv){
 if(argc>1){smartify::PhoneBond b;b.set(address,irk,ltk,std::strcmp(argv[1],"pending-disconnect")!=0,1);smartify::phoneBondA.saved=b;}
 startBracelet(0x12345678);testNow=750;loop();CHECK(radioReady && motorReady);
 for(auto* candidate:phoneService.characteristics)if(candidate->uuid=="19B2000C-E8F2-537E-4F6C-D104768A1214")relay=candidate;
 CHECK(relay);CHECK(relay->properties==(BLERead|BLEWrite|BLENotify|BLEEncryption));reply(0,0,0,false,0,0);
 if(argc>1){
  if(!std::strcmp(argv[1],"pending-disconnect")){
   openSetup();connect();CHECK(send(1,1)[6]==5);CHECK(!phoneBond.enabled());disconnect();loop();
   CHECK(phoneBond.enabled() && BLE.advertising && !motorWasOn && BLE.pairable==NO);
   connect();reply(0,0,0,false,0,0);CHECK(send(3,1,1,22)[6]==4);
   std::puts("PASS: disconnect during Pending enable preserves advertising after bond persistence");return 0;
  }
  CHECK(BLE.advertising && BLE.pairable==NO && phone.mode()==smartify::Mode::phone);
  if(!std::strcmp(argv[1],"preview")){
   connect();CHECK(send(1,1)[6]==5);loop();
   uint8_t preview[20]={1,4,1,0,0,0,0,0,0,0,2};commandCharacteristic.writeValue(preview,20);onCommand(BLEDevice{},commandCharacteristic);
   CHECK(phone.previewActive() && motorWasOn);send(3,2,2,1);reply(3,2,0,true,0,1);CHECK(phone.previewActive());
   send(3,3,1,2);reply(3,3,0,true,1,1);CHECK(!phone.previewActive() && motorWasOn);
   preview[2]=2;commandCharacteristic.writeValue(preview,20);onCommand(BLEDevice{},commandCharacteristic);
   CHECK(resultCharacteristic.value()[6]==3 && !phone.previewActive());send(4,4,1,2);CHECK(!motorWasOn);
   std::puts("PASS: Android ordinary events preserve preview, calls interrupt preview and active relay rejects a new preview");return 0;
  }
  if(!std::strcmp(argv[1],"handoff")){
   fakeSource=std::make_shared<RemoteCharacteristic>();fakeChanged=std::make_shared<RemoteCharacteristic>();
   fakeData=std::make_shared<RemoteCharacteristic>();fakeControl=std::make_shared<RemoteCharacteristic>();
   connect();duringDiscovery=[] {CHECK(send(1,1)[6]==5);};loop();duringDiscovery=nullptr;
   CHECK(BLE.discoveries==1 && !ancs.notifications.active() && !motorWasOn);loop();reply(1,1,0,true,0,0);
   CHECK(!fakeSource->handler && !fakeData->handler && !fakeChanged->handler);
   fakeSource->length=8;fakeSource->data[2]=1;fakeSource->data[3]=1;fakeSource->data[4]=40;
   onPhoneNotification(BLEDevice{},BLECharacteristic(fakeSource));onPhoneServiceChanged(BLEDevice{},BLECharacteristic(fakeChanged));
   CHECK(!motorWasOn && !ancs.notifications.active());send(3,2,1,41);CHECK(motorWasOn);
   loop();CHECK(BLE.discoveries==1 && motorWasOn);disconnect();connect();loop();
   CHECK(BLE.discoveries==2 && fakeSource->handler && phoneStatusCharacteristic.data[1]==3);
   std::puts("PASS: Android invalidates in-flight ANCS discovery and late callbacks; iPhone reconnect still works");return 0;
  }
  connect();CHECK(send(3,1,1,50)[6]==4);CHECK(!motorWasOn);
  CHECK(send(1,2)[6]==5);loop();reply(1,2,0,true,0,0);CHECK(BLE.discoveries==0);
  CHECK(send(3,3,1,50)[6]==0 && motorWasOn);disconnect();
  CHECK(BLE.advertising && BLE.pairable==NO && !motorWasOn);
  connect();reply(0,0,0,false,0,0);CHECK(send(3,1,1,50)[6]==4);
  CHECK(send(1,2)[6]==5);loop();CHECK(send(3,3,1,50)[6]==0 && motorWasOn);
  std::puts("PASS: Android startup advertising, retained bond, reconnect opt-in and session UID reset");return 0;
 }
 openSetup();BLE.linked=true;onConnect(BLEDevice{});
 CHECK(send(1,1)[6]==4 && !phoneMode);CHECK(!phoneBond.pending());
 CHECK(storePhoneIRK(address,irk) && storePhoneLTK(address,ltk));BLE.encrypted=true;
 // An authenticated newly paired phone can enable while its first bond is queued.
 CHECK(send(1,1)[6]==5);reply(1,1,5,false,0,0);CHECK(!phoneBond.enabled() && !motorWasOn);
 CHECK(send(1,1)[6]==5);CHECK(send(3,2,1,10)[6]==2);CHECK(!motorWasOn);
 phoneBond.flush(true);CHECK(phoneBond.pending());loop();reply(1,1,0,true,0,0);
 CHECK(phoneBond.enabled() && phoneMode && phone.mode()==smartify::Mode::phone && BLE.discoveries==0);
 CHECK(send(1,1)[6]==0); // Completion replaces the cached Pending result.
 CHECK(send(3,3,2,10)[6]==0);reply(3,3,0,true,1,0);CHECK(motorWasOn);
 const auto ordinary=send(3,3,2,10);reply(3,3,0,true,1,0);CHECK(send(3,3,1,10)[6]==1);
 CHECK(send(3,4,2,10)[6]==0);reply(3,4,0,true,1,1);
 CHECK(send(3,5,2,11)[6]==0);reply(3,5,0,true,1,2);
 CHECK(send(3,6,1,12)[6]==0);reply(3,6,0,true,2,2);CHECK(motorWasOn);
 CHECK(send(3,7,1,13)[6]==0);reply(3,7,0,true,2,3);
 CHECK(send(4,8,1,13)[6]==0 && motorWasOn);CHECK(send(4,9,1,12)[6]==0 && !motorWasOn);
 CHECK(send(3,10,1,12)[6]==0 && !motorWasOn);
 CHECK(send(3,11,2,14)[6]==0 && !motorWasOn);testNow+=6000;loop();
 CHECK(send(3,12,2,15)[6]==0 && motorWasOn);
 // Household ownership cancels relay playback and prevents queued replay.
 BLEDevice sensor;sensor.advertised=smartify::SensorPacket{1,42,9,1}.encode();sensor.advertisedSize=24;
 onSensorDiscovered(sensor);receiveSensorEvent();CHECK(household.active() && motorOwner==2);
 const uint32_t before=u32(relay->value()+8);send(3,13,1,16);CHECK(u32(relay->value()+8)==before);
 testNow+=11000;loop();CHECK(!household.active() && !motorWasOn);
 send(3,14,1,16);CHECK(!motorWasOn);
 // iPhone control cannot steal an Android session.
 uint8_t ios[20]={1,0};phoneControlCharacteristic.writeValue(ios,20);onPhoneControl(BLEDevice{},phoneControlCharacteristic);
 CHECK(phoneBond.enabled() && phoneMode);loop();CHECK(BLE.discoveries==0);
 send(3,15,1,17);CHECK(motorWasOn);
 // Firmware call policy applies to relay calls and cancels before flash.
 uint8_t policy[20]={1,4,1,0,0,0,0};alertControlCharacteristic.writeValue(policy,20);onAlertControl(BLEDevice{},alertControlCharacteristic);
 CHECK(!motorWasOn);loop();CHECK(!ancs.settings.callsAllowed());send(3,16,1,18);CHECK(!motorWasOn);
 testNow+=6000;send(3,17,2,19);CHECK(motorWasOn);
 // Disable stops immediately but stays Pending until the bond record is durable.
 CHECK(send(2,18)[6]==5 && !motorWasOn);CHECK(phoneBond.enabled());flashFails=true;loop();flashFails=false;
 CHECK(relay->value()[6]==3 && !relay->value()[7] && phoneBond.enabled());CHECK(send(2,18)[6]==3);
 CHECK(send(2,19)[6]==5);loop();CHECK(relay->value()[6]==0 && !phoneBond.enabled() && !phoneMode);
 CHECK(send(3,20,2,20)[6]==4 && !motorWasOn);
 motorReady=false;CHECK(send(1,21)[6]==6);motorReady=true;
 CHECK(send(1,22)[6]==5);flashFails=true;loop();flashFails=false;CHECK(relay->value()[6]==3 && !relay->value()[7]);
 CHECK(send(1,23)[6]==5);loop();CHECK(relay->value()[6]==0 && phoneBond.enabled());
 // Wire validation consumes a new ID but never starts an alert.
 uint32_t id=24;auto invalid=packet(3,id++,2,99);invalid[0]=2;CHECK(write(invalid.data(),20)[6]==1);
 invalid=packet(3,id++,3,99);CHECK(write(invalid.data(),20)[6]==1);
 invalid=packet(3,id++,2,0);CHECK(write(invalid.data(),20)[6]==1);
 invalid=packet(3,id++,2,99);invalid[19]=1;CHECK(write(invalid.data(),20)[6]==1);
 invalid=packet(1,id++,2,0);CHECK(write(invalid.data(),20)[6]==1);
 CHECK(send(99,id++)[6]==6);CHECK(send(1,0)[6]==1);
 invalid=packet(3,id++,2,99);CHECK(write(invalid.data(),19)[6]==1);
 uint8_t oversized[21]={1,3};CHECK(write(oversized,21)[6]==1);
 CHECK(send(3,3,2,10)[6]==1); // Request 3 was evicted; it cannot run again.
 BLE.encrypted=false;CHECK(send(3,id,2,99)[6]==4);BLE.encrypted=true;testNow+=6000;
 CHECK(send(3,id++,2,99)[6]==0 && motorWasOn);
 // Exact retry returns the original counters even after later notifications.
 const auto last=send(4,id,2,99);CHECK(!motorWasOn);CHECK(send(4,id,2,99)==last);++id;
 (void)ordinary;
 disconnect();CHECK(BLE.advertising && BLE.pairable==NO && !motorWasOn);
 connect(false);CHECK(send(1,1)[6]==4);CHECK(getPhoneLTK(address,ltk));CHECK(send(3,1,2,99)[6]==4);
 CHECK(send(1,2)[6]==5);loop();CHECK(send(3,3,2,99)[6]==0 && motorWasOn);
 uint8_t stranger[6]={9,2,3,4,5,6};CHECK(!getPhoneLTK(stranger,ltk));
 std::puts("PASS: Android encrypted relay, persistence failure/retry, wire validation, request dedup, call/removal/coalescing and household priority");
}
