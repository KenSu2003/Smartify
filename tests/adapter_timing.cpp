// Execute the production .ino, replacing only physical Arduino/BLE/I2C/USB APIs.
#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cstdio>
#include <cstdlib>
uint32_t testNow=0;
SlowSerial Serial;
FakeWire Wire;
FakeBLE BLE;
FakeHCI HCI;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s (clock=%u)\n",__LINE__,#x,testNow); std::exit(1); } } while(0)
int main() {
  // Skip setup's physical SAMD identity read; initialize the actual runtime state.
  motorReady=radioReady=identityReady=wasSetup=true;
  phone=smartify::PhoneLink(true); CHECK(phone.enterSetup(0)); CHECK(phone.connect(0));
  // Exercise the production GATT callback and retain history across disconnect.
  bootSession=9;
  CHECK(eventJournal.record(42,1,1,1,0,0));
  uint8_t begin[20]={1,1,7,0,0,0,9};
  syncControlCharacteristic.writeValue(begin,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[0]==1 && syncStatusCharacteristic.data[14]==1);
  uint8_t select[20]={1,2,7,0,0,0,9,0,0,0,0,0,0,0,1};
  syncControlCharacteristic.writeValue(select,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncEventCharacteristic.data[0]==1 && syncEventCharacteristic.data[4]==1);
  const uint8_t packet[]={1,4,42,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0};
  commandCharacteristic.writeValue(packet,20);
  onCommand(BLEDevice{},commandCharacteristic);
  CHECK(testNow==0); CHECK(Serial.outputCalls==0); CHECK(Serial.boolCalls==0);
  CHECK(haptic.transitions.size()==1); CHECK(haptic.transitions[0]==std::make_pair(0u,true));
  // A newly opened, stalled terminal and status request cannot delay the motor.
  Serial.input="status\n";
  testNow=149; loop(); CHECK(testNow==149);
  testNow=150; loop(); CHECK(testNow==150);
  testNow=300; loop(); CHECK(testNow==300);
  CHECK(Serial.outputCalls==0); CHECK(Serial.boolCalls==0);
  testNow=450; loop();
  CHECK(haptic.transitions.size()==4);
  CHECK(haptic.transitions[1]==std::make_pair(150u,false));
  CHECK(haptic.transitions[2]==std::make_pair(300u,true));
  CHECK(haptic.transitions[3]==std::make_pair(450u,false));
  CHECK(!phone.previewActive()); CHECK(Serial.outputCalls>0);
  // Disconnect takes the real adapter's stop path before any stalled USB write.
  testNow=1000; commandCharacteristic.data[2]=43;
  onCommand(BLEDevice{},commandCharacteristic); CHECK(testNow==1000);
  testNow=1010; onDisconnect(BLEDevice{});
  CHECK(haptic.transitions.back()==std::make_pair(1010u,false));
  CHECK(testNow==1010); CHECK(!phone.motorOn());
  CHECK(syncStatusCharacteristic.data[0]==0 && syncEventCharacteristic.data[0]==0);
  syncControlCharacteristic.writeValue(begin,20); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[0]==0);
  CHECK(phone.enterSetup(1010)); CHECK(phone.connect(1010));
  onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[14]==1);
  syncControlCharacteristic.writeValue(begin,19); onSyncControl(BLEDevice{},syncControlCharacteristic);
  CHECK(syncStatusCharacteristic.data[0]==0 && syncEventCharacteristic.data[0]==0);
  std::puts("PASS: production adapter transitions remain 0/150/300/450ms with a stalled USB diagnostic sink; disconnect stops before logging");
}
