// Execute the production .ino with fake Arduino/BLE/I2C/USB hardware.
#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cstdio>
#include <cstdlib>
uint32_t testNow=0;
SlowSerial Serial;
FakeWire Wire;
FakeBLE BLE;
FakeHCI HCI;
bool flashFails=false;
std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged;
void (*duringSubscribe)()=nullptr;
void (*duringPaired)()=nullptr;
void (*duringDiscovery)()=nullptr;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s (clock=%u)\n",__LINE__,#x,testNow); std::exit(1); } } while(0)
int main() {
  motorReady=radioReady=identityReady=wasSetup=true;
  phone=smartify::PhoneLink(true,true); phone.enterPhone(); CHECK(phone.connect(0));
  sourceID=0x12345678; bootSession=9;
  BLE.scanOK=false; serviceSensorScan(); CHECK(!BLE.scanning);
  BLE.scanOK=true; testNow=5000; serviceSensorScan(); CHECK(BLE.scanning);
  refreshInfo(); CHECK((infoCharacteristic.data[14]&1)==0);
  BLEDevice node; node.advertised=smartify::SensorPacket{1,42,7,1}.encode(); node.advertisedSize=24;
  onSensorDiscovered(node); CHECK(haptic.transitions.empty());
  loop(); CHECK(household.active() && haptic.transitions.back().second);
  const auto started=testNow;
  for(unsigned i=1;i<100;++i) { testNow=started+i; onSensorDiscovered(node); loop(); }
  onDisconnect(BLEDevice{}); CHECK(household.active()); CHECK(haptic.transitions.back().second);
  testNow=started+5000; loop(); CHECK(!household.active() && !haptic.transitions.back().second);
  phone.enterPhone(); CHECK(phone.connect(testNow));
  uint8_t begin[20]={1,1,7,0,0,0,9}; syncControlCharacteristic.writeValue(begin,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[1]==2 && syncStatusCharacteristic.data[14]==1);
  begin[1]=2; begin[14]=1; syncControlCharacteristic.writeValue(begin,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncEventCharacteristic.data[1]==1 && syncEventCharacteristic.data[2]==1 && syncEventCharacteristic.data[8]==42);
  std::puts("PASS: production discovery, scan retry, vibration, disconnect isolation and event synchronization");
}
