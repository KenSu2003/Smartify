#include "../bracelet.ino"
#include <cstdio>
#include <cstdlib>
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
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
int main(int argc,char**) {
  const uint32_t start=argc>1?0xffffff00u:0u;
  testNow=start; BLE.beginFailures=1; haptic.beginFailures=1;
  startBracelet(0x12345678);
  CHECK(BLE.beginCalls==0 && haptic.beginCalls==0);
  testNow=start+749; loop(); CHECK(BLE.beginCalls==0);
  testNow=start+750; loop();
  CHECK(BLE.beginCalls==1 && BLE.endCalls==1 && !radioReady);
  CHECK(haptic.beginCalls==0 && BLE.services==0);
  testNow=start+1499; loop(); CHECK(BLE.beginCalls==1);
  testNow=start+1500; loop();
  CHECK(radioReady && identityReady && BLE.beginCalls==2 && BLE.services==1);
  CHECK(!motorReady && haptic.beginCalls==1 && BLE.scanning);
  openSetup(); CHECK(BLE.advertising); CHECK(phone.connect(testNow));
  CHECK((infoCharacteristic.data[14]&2)==0);
  testNow=start+1999; loop(); CHECK(haptic.beginCalls==1);
  testNow=start+2000; loop();
  CHECK(motorReady && haptic.beginCalls==2 && phone.connected());
  const std::vector<std::pair<int,int>> expectedWaveforms={{0,118},{1,0}};
  CHECK(haptic.waveforms==expectedWaveforms);
  CHECK((infoCharacteristic.data[14]&2)==2 && infoCharacteristic.length==20);
  CHECK(BLE.services==1 && BLE.beginCalls==2);
  for(const auto& transition:haptic.transitions) CHECK(!transition.second);
  uint8_t command[20]={1,4,1,0,0,0,0,0,0,0,2};
  commandCharacteristic.writeValue(command,20); onCommand(BLEDevice{},commandCharacteristic);
  CHECK(resultCharacteristic.data[6]==0 && phone.previewActive() && haptic.transitions.back().second);
  const unsigned attempts=haptic.beginCalls;
  testNow+=200; loop(); CHECK(haptic.beginCalls==attempts && BLE.beginCalls==2);
  std::puts("PASS: startup waits for radio, retries failures, recovers the motor and preserves the phone session");
}
