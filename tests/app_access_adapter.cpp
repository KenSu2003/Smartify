// Exercise automatic phone access through the production firmware.
#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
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
int main(int argc,char** argv) {
  const bool retry=argc>1 && std::strcmp(argv[1],"retry")==0;
  const bool bonded=argc>1 && std::strcmp(argv[1],"bonded")==0;
  const bool scanRetry=argc>1 && std::strcmp(argv[1],"scan-retry")==0;
  const bool scanEnableRetry=argc>1 && std::strcmp(argv[1],"scan-enable-retry")==0;
  const uint32_t start=argc>1 && std::strcmp(argv[1],"wrap")==0?0xffffff00u:0;
  if(bonded) {
    uint8_t address[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2};
    smartify::PhoneBond saved; saved.set(address,irk,ltk,false,1); smartify::phoneBondA.saved=saved;
  }
  if(retry) BLE.advertiseFailures=1;
  if(scanRetry) HCI.scanConfigFailures=1;
  if(scanEnableRetry) HCI.scanEnableFailures=1;
  // The physical SPI radio can fail advertising configuration during a scan.
  BLE.advertiseRequiresIdleScan=true;
  testNow=start; startBracelet(0x12345678);
  testNow=start+750; loop();
  if(scanRetry || scanEnableRetry) {
    CHECK(radioReady && motorReady && BLE.advertising && !BLE.scanning && !scanActive);
    CHECK(HCI.scanStarts==(scanRetry?0u:1u));
    testNow=start+5750; loop();
  }
  if(retry) {
    CHECK(radioReady && motorReady && BLE.scanning && !BLE.advertising);
    testNow=start+1749; servicePhoneAccess(); CHECK(BLE.advertiseCalls==1);
    testNow=start+1750; loop(); CHECK(BLE.advertiseCalls==2);
  }
  CHECK(radioReady && motorReady && BLE.scanning && BLE.advertising);
  CHECK(HCI.scanWindow>0 && HCI.scanWindow<HCI.scanInterval);
  CHECK(phone.mode()==smartify::Mode::setup && !phoneBond.enabled());
  CHECK(BLE.pairable==(bonded?NO:ONCE));
  testNow=start+120000; loop();
  CHECK(BLE.advertising);
  BLE.linked=true; BLE.advertising=false; onConnect(BLEDevice{});
  CHECK(phone.connected());
  testNow=start+240000; loop(); CHECK(phone.connected() && BLE.linked);

  // A connected phone must not interrupt a doorbell's five-second playback.
  BLEDevice doorbell;
  doorbell.advertised=smartify::SensorPacket{1,42,7,1}.encode(); doorbell.advertisedSize=24;
  onSensorDiscovered(doorbell); loop(); CHECK(household.active() && motorWasOn);
  const uint32_t ringAt=testNow;
  testNow=ringAt+5000; loop(); CHECK(!household.active() && !motorWasOn && phone.connected());
  uint8_t begin[20]={1,1,1};
  for(unsigned i=0;i<8;++i) begin[6+i]=uint8_t(bootSession>>(8*i));
  syncControlCharacteristic.writeValue(begin,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[1]==2 && syncStatusCharacteristic.data[14]==1);

  uint8_t preview[20]={1,4,1,0,0,0,0,0,0,0,2};
  commandCharacteristic.writeValue(preview,20); onCommand(BLEDevice{},commandCharacteristic);
  CHECK(phone.previewActive() && motorWasOn);
  BLE.linked=false; onDisconnect(BLEDevice{}); loop();
  CHECK(!phone.previewActive() && !motorWasOn && BLE.advertising && BLE.scanning);
  BLE.linked=true; BLE.advertising=false; onConnect(BLEDevice{}); CHECK(phone.connected());
  testNow+=120000; loop(); CHECK(phone.connected());

  // USB exit remains an explicit bench pause; setup resumes discovery.
  Serial.input="exit\n"; loop(); testNow+=5000; loop();
  CHECK(!BLE.advertising && !phone.connected() && BLE.scanning);
  Serial.input="setup\n"; loop(); CHECK(BLE.advertising);
  CHECK(BLE.pairable==(bonded?NO:ONCE));
  std::puts("PASS: automatic discovery, long connection, doorbell playback and sync, reconnect and USB pause");
}
