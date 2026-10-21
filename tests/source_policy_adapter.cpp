#include "../firmware/SmartifyBracelet/SmartifyBracelet.ino"
#include <cassert>
#include <cstdio>
uint32_t testNow=0;SlowSerial Serial;FakeWire Wire;FakeBLE BLE;FakeHCI HCI;bool flashFails=false;
std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged,fakeData,fakeControl;
void (*duringSubscribe)()=nullptr;void (*duringPaired)()=nullptr;void (*duringDiscovery)()=nullptr;
static void sensor(uint8_t kind,uint32_t id){BLEDevice node;node.advertised=smartify::SensorPacket{kind,42,9,id}.encode();node.advertisedSize=24;onSensorDiscovered(node);receiveSensorEvent();}
static void sources(uint8_t mask,uint8_t id){uint8_t b[20]={1,8,id,0,0,0,mask};alertControlCharacteristic.writeValue(b,20);onAlertControl(BLEDevice{},alertControlCharacteristic);}
static uint8_t preview(uint8_t op,uint8_t id){uint8_t b[20]={1,op,id,0,0,0,0,0,0,0,2};commandCharacteristic.writeValue(b,20);onCommand(BLEDevice{},commandCharacteristic);return resultCharacteristic.data[6];}
int main(){
 radioReady=motorReady=identityReady=true;sourceID=7;bootSession=9;phone=smartify::PhoneLink(true,true);phoneBond.load();openSetup();BLE.linked=true;onConnect(BLEDevice{});
 uint8_t address[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2};assert(storePhoneIRK(address,irk) && storePhoneLTK(address,ltk));phoneBond.flush(false);BLE.encrypted=true;alertBond=currentAlertBond();alertStore.load(alertBond);
 sensor(2,1);sensor(1,2);assert(household.active() && motorWasOn && householdPriority);
 sources(2,1);assert(!household.active() && !motorWasOn && !householdPriority);assert(alertStatusCharacteristic.data[6]==7 && alertStatusCharacteristic.data[18]==15);
 alertStore.flush(false);refreshAlertSettings();assert(alertStatusCharacteristic.data[6]==0 && alertStatusCharacteristic.data[18]==2);
 sensor(2,3);assert(!household.active() && !householdPriority);assert(preview(7,1)==6);assert(preview(4,2)==0 && phone.previewActive() && !phone.alarmActive());
 sources(0,2);assert(phone.previewActive());phone.cancelPreview();applyMotor();alertStore.flush(false);
 sources(15,3);alertStore.flush(false);updateHousehold();assert(!household.active());sensor(2,3);assert(!household.active());
 assert(preview(7,3)==0 && phone.alarmActive());sources(7,4);assert(!phone.previewActive() && !motorWasOn);flashFails=true;alertStore.flush(false);flashFails=false;updateHousehold();assert(ancs.settings.sourcesAllowed()==15 && !phone.previewActive());
 assert(preview(7,4)==0);sources(16,5);assert(phone.alarmActive() && alertStatusCharacteristic.data[6]==1);phone.cancelPreview();applyMotor();
 sensor(3,4);assert(household.kind()==3);sources(13,6);assert(!household.active() && !motorWasOn);alertStore.flush(false);sensor(1,5);assert(household.kind()==1);sources(12,7);assert(!household.active());
 flashFails=true;alertStore.flush(false);flashFails=false;updateHousehold();assert(ancs.settings.sourcesAllowed()==13 && !household.active());sensor(1,5);assert(!household.active());sensor(1,6);assert(household.kind()==1);
 std::puts("PASS: production pending source cancellation, quiet event history, alarm/manual independence and failed persistence");
}
