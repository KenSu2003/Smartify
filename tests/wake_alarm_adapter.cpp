#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cassert>
#include <cstdio>
uint32_t testNow=0;SlowSerial Serial;FakeWire Wire;FakeBLE BLE;FakeHCI HCI;bool flashFails=false;
std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged,fakeData,fakeControl;
void (*duringSubscribe)()=nullptr;void (*duringPaired)()=nullptr;void (*duringDiscovery)()=nullptr;
static void put(uint8_t* b,uint32_t v){for(unsigned i=0;i<4;++i)b[i]=uint8_t(v>>(8*i));}
static uint32_t get(const uint8_t* b){return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24;}
static void command(uint8_t op,uint32_t id,uint32_t revision,uint32_t time){
 uint8_t p[20]={1,op};put(p+2,id);put(p+6,revision);put(p+10,time);
 wakeControlCharacteristic.writeValue(p,20);onWakeControl(BLEDevice{},wakeControlCharacteristic);
 assert(wakeStatusCharacteristic.data[1]==0);
}
static void sensor(uint8_t kind,uint32_t event){
 BLEDevice node;node.advertised=smartify::SensorPacket{kind,42,7,event}.encode();node.advertisedSize=24;
 onSensorDiscovered(node);loop();
}
static void history(uint32_t sequence){
 uint8_t p[20]={1,1,8};for(unsigned i=0;i<8;++i)p[6+i]=uint8_t(bootSession>>(i*8));
 syncControlCharacteristic.writeValue(p,20);onSyncControl(BLEDevice{},syncControlCharacteristic);
 assert(syncStatusCharacteristic.data[14]==2);
 p[1]=2;put(p+14,sequence);syncControlCharacteristic.writeValue(p,20);onSyncControl(BLEDevice{},syncControlCharacteristic);
}
static unsigned wakeWrites=0;
static void stalledWakeWrite(const char* uuid) {
 if(std::strcmp(uuid,"19B2000E-E8F2-537E-4F6C-D104768A1214"))return;
 ++wakeWrites;assert(!household.active()&&!wakeAlarm.active()&&!motorWasOn);
 testNow+=1000;
}
static void flashMotorStopped(){assert(!motorWasOn);}
int main(int argc,char** argv){
 startBracelet(0x12345678);testNow=1000;loop();assert(motorReady&&radioReady);
 BLE.linked=true;onConnect(BLEDevice{});assert(phone.connected());
 if(argc>1 && std::strcmp(argv[1],"io-order")==0){
   command(1,1,0,1793822400u);command(2,2,0,1793822410u);
   beforeLocalWrite=stalledWakeWrite;
   testNow+=5000;sensor(1,1);assert(motorWasOn);assert(wakeWrites==0);
   testNow+=1000;sensor(2,2);const auto fireAt=testNow;
   testNow=fireAt+75;updateHousehold();assert(!motorWasOn&&wakeWrites==0);
   testNow=fireAt+150;updateHousehold();assert(motorWasOn&&wakeWrites==0);
   beforeRawFlashWrite=flashMotorStopped;
   testNow=fireAt+5000;loop();assert(wakeAlarm.active());assert(wakeWrites==0);
   testNow+=5000;loop();assert(!wakeAlarm.active());assert(wakeWrites==1);
   testNow+=2000;loop();assert(wakeWrites==1);
   std::puts("PASS: deferred wake status, stopped motor before flash and no periodic BLE writes");return 0;
 }
 if(argc>1){
   const bool disconnected=std::strcmp(argv[1],"disconnected")==0;
   if(disconnected){BLE.linked=false;onDisconnect(BLEDevice{});loop();}
   sensor(1,1);assert(household.kind()==1&&motorWasOn);
   testNow+=1000;sensor(2,2);assert(household.kind()==2&&motorWasOn);
   const auto fireAt=testNow;testNow=fireAt+75;updateHousehold();assert(!motorWasOn);
   testNow=fireAt+150;updateHousehold();assert(motorWasOn);
   testNow=fireAt+5000;loop();assert(!household.active());
   if(disconnected){BLE.linked=true;onConnect(BLEDevice{});}
   assert(phone.connected());history(1);assert(syncEventCharacteristic.data[1]==1&&syncEventCharacteristic.data[2]==2);
   history(2);assert(syncEventCharacteristic.data[1]==2&&syncEventCharacteristic.data[2]==1);
   std::puts("PASS: production fire-over-doorbell motor rhythm and interrupted/completed event history");return 0;
 }
 command(1,1,0,1793822400u);command(2,2,0,1793822410u);
 assert(get(wakeStatusCharacteristic.data.data()+16)==1793822410u);
 BLE.linked=false;onDisconnect(BLEDevice{});assert(!phone.connected());
 testNow+=10000;loop();assert(wakeAlarm.active()&&motorWasOn&&motorOwner==3);
 sensor(2,1);assert(household.kind()==2&&!wakeAlarm.active()&&motorOwner==2);
 testNow+=5000;loop();assert(!motorWasOn);
 BLE.linked=true;onConnect(BLEDevice{});
 command(1,1,0,1793822500u);command(2,2,2,1793822510u);command(3,3,3,0);
 testNow+=10000;loop();assert(!wakeAlarm.active());
 std::puts("PASS: production alarm set/read/cancel, disconnected motor output and fire preemption");
}
