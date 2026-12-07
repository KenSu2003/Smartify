#include "../bracelet.ino"
#include <cstdio>
#include <cstdlib>
#include "HapticExpectations.h"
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
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s (clock=%u)\n",__LINE__,#x,testNow); std::exit(1); } } while(0)
static void request(uint8_t id,uint8_t pattern) {
  const uint8_t packet[]={1,4,id,0,0,0,0,0,0,0,pattern,0,0,0,0,0,0,0,0,0};
  commandCharacteristic.writeValue(packet,20);
  onCommand(BLEDevice{},commandCharacteristic);
  CHECK(resultCharacteristic.data[2]==id);
  CHECK(resultCharacteristic.data[6]==0);
}
static void sync() {
  uint8_t begin[20]={1,1,7,0,0,0,9};
  syncControlCharacteristic.writeValue(begin,20);
  onSyncControl(BLEDevice{},syncControlCharacteristic);
}
int main() {
  motorReady=radioReady=identityReady=wasSetup=true;
  phone=smartify::PhoneLink(true); CHECK(phone.enterSetup(0)); CHECK(phone.connect(0));
  sourceID=0x12345678; bootSession=9; refreshInfo();
  CHECK(infoCharacteristic.data[16]==3);
  sync();
  CHECK(syncStatusCharacteristic.data[0]==1 && syncStatusCharacteristic.data[14]==0);
  CHECK(eventJournal.record(42,1,1,1,0,0));

  for (uint8_t pattern=1;pattern<=3;++pattern) {
    const uint32_t start=(pattern-1)*6000;
    testNow=start; Serial=SlowSerial{}; haptic.transitions.clear();
    request(pattern,pattern);
    CHECK(testNow==start && Serial.outputCalls==0 && Serial.boolCalls==0);
    testNow=start+1; sync();
    CHECK(syncStatusCharacteristic.data[0]==1 && syncStatusCharacteristic.data[14]==1);
    uint8_t select[20]={1,2,7,0,0,0,9,0,0,0,0,0,0,0,1};
    syncControlCharacteristic.writeValue(select,20);
    onSyncControl(BLEDevice{},syncControlCharacteristic);
    CHECK(syncEventCharacteristic.data[0]==1 && syncEventCharacteristic.data[4]==1);
    Serial.input="status\n";
    for (uint32_t elapsed=1;elapsed<5000;++elapsed) {
      testNow=start+elapsed; loop(); CHECK(testNow==start+elapsed);
    }
    CHECK(Serial.outputCalls==0 && Serial.boolCalls==0);
    testNow=start+5000; loop();
    CHECK(!phone.previewActive() && !phone.motorOn()); CHECK(Serial.outputCalls>0);
    std::vector<std::pair<uint32_t,bool>> expected;
    for(const auto& pulse:expectedPulses(pattern)) {
      expected.push_back({start+pulse.first,true});
      expected.push_back({start+pulse.second,false});
    }
    CHECK(haptic.transitions==expected);
    sync();
    CHECK(syncStatusCharacteristic.data[14]==1);
  }

  testNow=18000; request(4,2);
  auto count=haptic.transitions.size();
  testNow=21110; loop();
  CHECK(testNow==21110 && phone.motorOn());
  CHECK(haptic.transitions.size()==count+2);
  CHECK(haptic.transitions[count]==std::make_pair(21110u,false));
  CHECK(haptic.transitions.back()==std::make_pair(21110u,true));
  loop(); CHECK(haptic.transitions.size()==count+2);
  testNow=21150; onDisconnect(BLEDevice{});
  CHECK(haptic.transitions.back()==std::make_pair(21150u,false));
  CHECK(testNow==21150 && !phone.motorOn());
  CHECK(syncStatusCharacteristic.data[0]==0 && syncEventCharacteristic.data[0]==0);
  sync(); CHECK(syncStatusCharacteristic.data[0]==0);
  CHECK(phone.enterSetup(21150)); CHECK(phone.connect(21150));
  sync(); CHECK(syncStatusCharacteristic.data[14]==1);
  uint8_t begin[20]={1,1,7,0,0,0,9};
  syncControlCharacteristic.writeValue(begin,19); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[0]==0 && syncEventCharacteristic.data[0]==0);
  std::puts("PASS: production adapter runs three five-second patterns, syncs during playback, skips late cycles and stops on disconnect");
}
