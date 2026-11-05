// Smartify bracelet: household events, phone alerts and event sync.
// Patterns: bracelet@b21bfe6. Motor: ERM / library 1 / effect 14.
#include <Arduino.h>
#include <Wire.h>
#include <ArduinoBLE.h>
#include <utility/HCI.h>  // Both pinned radio profiles expose the HCI interface.
#include <Adafruit_DRV2605.h>
#include "PhoneLink.h"
#include "PhoneBondStore.h"
#include "AndroidRelay.h"
#include "AncsClient.h"
#include "BraceletAlertStore.h"
#include "DeferredDiagnostics.h"
#include "EventJournal.h"
#include "HouseholdAlerts.h"
#include "SensorInbox.h"
#include "WakeAlarmStore.h"

#if !defined(ARDUINO_SAMD_NANO_33_IOT)
#error "This adapter is for Arduino Nano 33 IoT only. Verify board, motor, and wiring before porting."
#endif

// Set to 1 after the radio coexistence checklist passes on the installed boards.
#ifndef SMARTIFY_CONCURRENT_RADIO_VERIFIED
#define SMARTIFY_CONCURRENT_RADIO_VERIFIED 0
#endif

constexpr char kService[]="19B20000-E8F2-537E-4F6C-D104768A1214";
BLEService phoneService(kService);
BLECharacteristic infoCharacteristic("19B20001-E8F2-537E-4F6C-D104768A1214",BLERead,20,true);
// Keep received length. ArduinoBLE pads fixed-length short writes and truncates
// oversized writes. A 21-byte buffer preserves an oversized length so validation
// can reject it. Accepted commands are exactly 20 bytes.
BLECharacteristic commandCharacteristic("19B20002-E8F2-537E-4F6C-D104768A1214",BLEWrite,21,false);
BLECharacteristic resultCharacteristic("19B20003-E8F2-537E-4F6C-D104768A1214",BLERead|BLENotify,20,true);
BLECharacteristic syncControlCharacteristic("19B20004-E8F2-537E-4F6C-D104768A1214",BLEWrite,21,false);
BLECharacteristic syncStatusCharacteristic("19B20005-E8F2-537E-4F6C-D104768A1214",BLERead,20,true);
BLECharacteristic syncEventCharacteristic("19B20006-E8F2-537E-4F6C-D104768A1214",BLERead,20,true);
BLECharacteristic phoneStatusCharacteristic("19B20007-E8F2-537E-4F6C-D104768A1214",BLERead|BLENotify,20,true);
BLECharacteristic phoneControlCharacteristic("19B20008-E8F2-537E-4F6C-D104768A1214",BLEWrite|BLEEncryption,21,false);
BLECharacteristic wakeControlCharacteristic("19B2000D-E8F2-537E-4F6C-D104768A1214",BLEWrite,21,false);
BLECharacteristic wakeStatusCharacteristic("19B2000E-E8F2-537E-4F6C-D104768A1214",BLERead|BLENotify,20,true);
smartify::WakeAlarmStore wakeStore;
smartify::WakeAlarm<smartify::WakeAlarmStore> wakeAlarm(wakeStore);
smartify::PhoneBondStore phoneBond;
smartify::AndroidRelay androidRelay(phoneBond);
smartify::AncsClient ancs;
smartify::BraceletAlertStore alertStore(ancs.settings);
BLECharacteristic alertControlCharacteristic("19B20009-E8F2-537E-4F6C-D104768A1214",BLEWrite|BLEEncryption,21,false);
BLECharacteristic alertStatusCharacteristic("19B2000A-E8F2-537E-4F6C-D104768A1214",BLERead|BLENotify|BLEEncryption,20,true);
BLECharacteristic alertDataCharacteristic("19B2000B-E8F2-537E-4F6C-D104768A1214",BLERead|BLEEncryption,20,true);
// Protocol packets are 20 bytes. Retain a 21st byte to reject oversized writes.
BLECharacteristic androidRelayCharacteristic("19B2000C-E8F2-537E-4F6C-D104768A1214",BLERead|BLEWrite|BLENotify|BLEEncryption,21,false);
uint32_t alertBond=0;
uint32_t currentAlertBond() {
  if(!phoneBond.bonded()) return 0;
  const auto& b=phoneBond.saved();uint32_t hash=2166136261u;
  for(auto v:b.address) hash=(hash^v)*16777619u;
  for(auto v:b.irk) hash=(hash^v)*16777619u;
  for(auto v:b.ltk) hash=(hash^v)*16777619u;
  return hash?hash:1;
}
void refreshAlertSettings() {
  uint8_t bytes[20];ancs.settings.status(bytes);
  if(alertStatusCharacteristic.valueLength()!=20 || std::memcmp(alertStatusCharacteristic.value(),bytes,20))alertStatusCharacteristic.writeValue(bytes,20);
  ancs.settings.data(bytes);alertDataCharacteristic.writeValue(bytes,20);
}
smartify::EventJournal eventJournal;
smartify::HouseholdAlerts household(eventJournal);
smartify::SensorInbox sensorInbox;
bool scanActive=false, scanAttempted=false, householdPriority=false;
uint32_t scanAttemptAt=0;
smartify::ExtendedMillis eventClock;
Adafruit_DRV2605 haptic;
smartify::PhoneLink phone(false);
smartify::DeferredDiagnostics diagnostics;
bool radioReady=false, motorReady=false, identityReady=false, motorWasOn=false;
uint8_t motorOwner=0;
bool phoneMode=false;
bool shutdownPending=false, wasSetup=false, serialWasOpen=false;
bool phoneAccessPaused=false, phoneAccessAttempted=false;
uint32_t phoneAccessAttemptAt=0;
uint32_t sourceID=0;
uint32_t startupAt=0, radioAttemptAt=0, motorAttemptAt=0;
bool radioAttempted=false, motorAttempted=false;
uint32_t motorWasTrigger=0;
uint64_t bootSession=0;
char serialLine[16];
size_t serialLength=0;
bool serialOverflow=false;

void applyMotor();
void updateHousehold();
bool phoneAlertActive() { return ancs.notifications.active() || androidRelay.notifications.active(); }
bool callsAllowed() { return ancs.settings.callsAllowed() && !ancs.settings.pendingDisablesCalls(); }
void applyPhonePolicy() { ancs.applyPolicy(); androidRelay.applyPolicy(callsAllowed()); }
void refreshAndroidRelay() {
  const auto& bytes=androidRelay.result();
  if(androidRelayCharacteristic.valueLength()!=20 || std::memcmp(androidRelayCharacteristic.value(),bytes.data(),20))
    androidRelayCharacteristic.writeValue(bytes.data(),20);
}
void onAndroidRelay(BLEDevice, BLECharacteristic characteristic) {
  updateHousehold();
  const bool authorized=phone.connected() && ancs.encrypted() && phoneBond.authenticated();
  const bool owned=androidRelay.ownsSession();
  androidRelay.notifications.setPreviewActive(phone.previewActive());
  androidRelay.control(characteristic.value(),size_t(characteristic.valueLength()),millis(),authorized,motorReady,callsAllowed());
  if(!owned && androidRelay.ownsSession()) ancs.suspend();
  if(androidRelay.notifications.active()) phone.cancelPreview();
  applyMotor();refreshAndroidRelay();
}
void applySourcePolicy() {
  const uint8_t sources=ancs.settings.effectiveSourcesAllowed();
  household.setAllowedSources(sources);
  phone.setAlarmAllowed((sources&8)!=0);
}
void onAlertControl(BLEDevice, BLECharacteristic characteristic) {
  const bool authenticated=phone.connected() && ancs.encrypted() && phoneBond.authenticated() && phoneBond.bonded();
  ancs.settings.control(characteristic.value(),size_t(characteristic.valueLength()),millis(),authenticated);
  updateHousehold();applyPhonePolicy();applyMotor();refreshAlertSettings();
}
void logLine(const char* text) { diagnostics.line(text); }

void applyMotor() {
  if(ancs.discovering()) return;
  const auto& notifications=androidRelay.ownsSession()?androidRelay.notifications:ancs.notifications;
  const bool phoneAlert=notifications.active();
  const uint8_t owner=household.active()?2:wakeAlarm.active()?3:phoneAlert?1:0;
  const bool on=motorReady && (owner==2?household.motorOn():owner==3?wakeAlarm.motorOn():phoneAlert?notifications.motorOn():phone.motorOn());
  const uint32_t trigger=owner==2?household.motorTrigger():owner==3?wakeAlarm.motorTrigger():phoneAlert?notifications.motorTrigger():phone.motorTrigger();
  if (on==motorWasOn && (!on || (trigger==motorWasTrigger && owner==motorOwner))) return;
  if (motorWasOn) haptic.stop();
  if (on) haptic.go();
  motorWasOn=on;
  motorWasTrigger=trigger; motorOwner=owner;
  logLine(on?"MOTOR trigger":"MOTOR stop");
}

void refreshWakeStatus(bool requested=false) {
  // ArduinoBLE notifications can wait for radio credits. Keep motor timing free of them.
  if(household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive() || ancs.discovering())return;
  const auto bytes=wakeAlarm.status(eventClock.update(millis()));
  const auto previous=wakeStatusCharacteristic.value();
  const bool changed=wakeStatusCharacteristic.valueLength()!=20 ||
    std::memcmp(previous,bytes.data(),12) || std::memcmp(previous+16,bytes.data()+16,4);
  if(requested || changed)wakeStatusCharacteristic.writeValue(bytes.data(),20);
}
void onWakeRead(BLEDevice, BLECharacteristic) {refreshWakeStatus(true);}
void onWakeControl(BLEDevice, BLECharacteristic characteristic) {
  updateHousehold();
  const bool blocked=household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive() || ancs.discovering();
  if(phone.connected())wakeAlarm.control(characteristic.value(),size_t(characteristic.valueLength()),eventClock.update(millis()),blocked);
  refreshWakeStatus();applyMotor();
}

void refreshInfo() {
  uint8_t bytes[20]; phone.deviceInfo(sourceID,bootSession,bytes);
  infoCharacteristic.writeValue(bytes,sizeof(bytes));
}

void logPacket(const char* label,const uint8_t* data,size_t size) {
  diagnostics.packet(label,data,size);
}

void clearSyncSnapshot() {
  eventJournal.clearSnapshot();
  syncStatusCharacteristic.writeValue(eventJournal.snapshotBytes().data(),20);
  syncEventCharacteristic.writeValue(eventJournal.eventBytes().data(),20);
}

void onSyncControl(BLEDevice, BLECharacteristic characteristic) {
  uint8_t bytes[21]; const int length=characteristic.readValue(bytes,sizeof(bytes));
  phone.tick(millis()); applyMotor();
  if (phone.connected() && (phone.mode()==smartify::Mode::setup || phone.mode()==smartify::Mode::phone)) {
    eventJournal.control(bytes,length>0?size_t(length):0,bootSession,eventClock.update(millis()));
  } else eventJournal.clearSnapshot();
  syncStatusCharacteristic.writeValue(eventJournal.snapshotBytes().data(),20);
  syncEventCharacteristic.writeValue(eventJournal.eventBytes().data(),20);
  phone.tick(millis()); applyMotor();
}

void onConnect(BLEDevice peer) {
  clearSyncSnapshot();
  if (!phone.connect(millis())) { shutdownPending=true; return; }
  wakeAlarm.connect();refreshWakeStatus();
  ancs.connected(peer);
  androidRelay.connected();refreshAndroidRelay();
  logLine("PHONE connected");
}

void onDisconnect(BLEDevice) {
  clearSyncSnapshot();
  // A pending relay setting can become durable after this callback returns.
  phoneMode=phoneMode || androidRelay.ownsSession();
  wakeAlarm.disconnect();phone.disconnect(); ancs.disconnected(); androidRelay.disconnected();refreshAndroidRelay(); phoneBond.disconnected(); applyMotor(); shutdownPending=true;
  logLine("PHONE disconnected; preview cleared");
}

void onCommand(BLEDevice, BLECharacteristic characteristic) {
  updateHousehold();
  uint8_t bytes[21];
  const int size=characteristic.readValue(bytes,sizeof(bytes));
  phone.setExternalMotorBusy(household.active() || wakeAlarm.active() || phoneAlertActive());
  auto reply=phone.command(bytes,size>0?size_t(size):0,millis());
  applyMotor();
  if (reply.available) resultCharacteristic.writeValue(reply.bytes.data(),reply.bytes.size());
  // Enqueue only: USB transmission is deferred until the preview has stopped.
  logPacket("COMMAND",bytes,size>0?size_t(size):0);
  if (reply.available) logPacket("RESULT",reply.bytes.data(),reply.bytes.size());
}

void pauseSensorScanForPhoneAccess() {
  if(!scanActive) return;
  // Drain scan traffic before configuring advertising on the SPI radio.
  BLE.stopScan(); scanActive=false; scanAttempted=false;
}

void closeSetup() {
  pauseSensorScanForPhoneAccess();
  clearSyncSnapshot();
  wakeAlarm.disconnect();phone.disconnect(); ancs.disconnected(); androidRelay.disconnected();refreshAndroidRelay(); applyMotor();
  phoneMode=false; phoneBond.allowPairing(false); BLE.setPairable(NO);
  if (radioReady) {
    BLE.stopAdvertise();
    if (BLE.connected()) BLE.disconnect();
    // Some stacks resume advertising after disconnect; explicitly stop again.
    BLE.stopAdvertise(); refreshInfo();
  }
  shutdownPending=false; wasSetup=false;
  logLine("SETUP closed; household receiver continues");
}

void openSetup() {
  phoneAccessPaused=false;
  if (!radioReady || !identityReady) {
    logLine("SETUP unavailable: check BLE startup and identity"); return;
  }
  if (phone.mode()==smartify::Mode::phone) { logLine("Phone alerts active; use exit to close the connection"); return; }
  if (!phone.enterSetup(millis())) { logLine("SETUP unchanged: already open or priority alert active"); return; }
  pauseSensorScanForPhoneAccess();
  // Clear the initial Result before connecting; notify after receiving a command.
  uint8_t zeros[20]={}; resultCharacteristic.writeValue(zeros,sizeof(zeros));
  phoneBond.allowPairing(!phoneBond.bonded()); BLE.setPairable(phoneBond.bonded()?NO:ONCE);
  refreshInfo();
  if (!BLE.advertise()) { closeSetup(); logLine("BLE advertising failed"); return; }
  wasSetup=true;
  logLine("PHONE available: scan for Smartify Bracelet");
}

void printStatus() {
  logLine("Smartify bracelet | Nano 33 IoT");
  char text[96]; snprintf(text,sizeof(text),"source=%08lX",static_cast<unsigned long>(sourceID)); logLine(text);
  snprintf(text,sizeof(text),"radio=%s motor=%s identity=%s",radioReady?"ready":"failed",
           motorReady?"initialized":"unavailable",identityReady?"ready":"failed"); logLine(text);
  logLine("Commands: setup, exit, status, forget (newline).");
}

void pollSerial() {
  if(household.active() || wakeAlarm.active()) return;
  // Serial.available/read are nonblocking; Serial's bool conversion is not.
  if (!phone.previewActive() && !phoneAlertActive() && !household.active()) {
    const bool open=bool(Serial);
    if (open && !serialWasOpen) printStatus();
    serialWasOpen=open;
  }
  // Limit input work per loop and discard the entire line if it exceeds the buffer.
  for (uint8_t n=0;n<16 && Serial.available();++n) {
    const char c=char(Serial.read());
    if(c=='\r') continue;
    if(c=='\n') {
      if (!serialOverflow) {
        serialLine[serialLength]='\0';
        if (!strcmp(serialLine,"setup")) openSetup();
        else if (!strcmp(serialLine,"exit")) { phoneAccessPaused=true; closeSetup(); }
        else if (!strcmp(serialLine,"status")) printStatus();
        else if (!strcmp(serialLine,"forget")) { phoneAccessPaused=true; closeSetup(); phoneBond.forget(); logLine(phoneBond.failed()?"Bond erase failed":"Phone bond cleared"); }
        else if (serialLength) logLine("Unknown command. Use setup, exit, status, or forget.");
      } else logLine("Command too long; ignored");
      serialLength=0; serialOverflow=false;
    } else if (serialLength<sizeof(serialLine)-1) serialLine[serialLength++]=c;
    else serialOverflow=true;
  }
}

int storePhoneIRK(uint8_t* address,uint8_t* irk) { return phoneBond.storeIRK(address,irk); }
int storePhoneLTK(uint8_t* address,uint8_t* ltk) { return phoneBond.storeLTK(address,ltk); }
int getPhoneLTK(uint8_t* address,uint8_t* ltk) { return phoneBond.getLTK(address,ltk); }
int getPhoneIRKs(uint8_t* count,uint8_t** types,uint8_t*** addresses,uint8_t*** keys) { return phoneBond.getIRKs(count,types,addresses,keys); }

void refreshPhoneStatus() {
  uint8_t bytes[20]; ancs.status(bytes);
  if(phoneStatusCharacteristic.valueLength()!=20 || std::memcmp(phoneStatusCharacteristic.value(),bytes,20))
    phoneStatusCharacteristic.writeValue(bytes,20);
}
void onPhoneNotification(BLEDevice, BLECharacteristic characteristic) {
  if(androidRelay.ownsSession()) return;
  if(!ancs.accepts(characteristic)) return;
  uint8_t bytes[8]; std::memcpy(bytes,characteristic.value(),8);
  if(!ancs.encrypted() || !phoneBond.authenticated() || !phoneMode || !phoneBond.enabled()) return;
  ancs.notifications.setPreviewActive(phone.previewActive());
  if(bytes[2]==1 && (!ancs.settings.callsAllowed() || ancs.settings.pendingDisablesCalls()))bytes[1]|=1;
  const uint32_t uid=uint32_t(bytes[4])|uint32_t(bytes[5])<<8|uint32_t(bytes[6])<<16|uint32_t(bytes[7])<<24;
  if(bytes[0]==2)ancs.appFilter.remove(uid);
  if(bytes[0]==0 && !(bytes[1]&0xe5) && bytes[2]!=1 && bytes[2]<=11 && !ancs.notifications.hasSeen(uid)) {
    if(!ancs.appFilter.hasPending(uid)) {
      // Discover metadata after playback, but never replay a coalesced notification.
      if(household.active() || wakeAlarm.active() || phone.previewActive() || ancs.notifications.active())bytes[1]|=1;
      if(!ancs.appFilter.offer(bytes,millis())) {bytes[1]|=1;ancs.notifications.receive(bytes,8,millis());}
    }
  } else if(ancs.notifications.receive(bytes,8,millis())) phone.cancelPreview();
  applyMotor();
}
void onPhoneData(BLEDevice, BLECharacteristic characteristic) {
  if(androidRelay.ownsSession()) return;
  if(!ancs.acceptsData(characteristic) || !ancs.encrypted() || !phoneBond.authenticated() || !phoneMode || !phoneBond.enabled()) return;
  ancs.appFilter.data(characteristic.value(),size_t(characteristic.valueLength()));
}
void onPhoneServiceChanged(BLEDevice, BLECharacteristic) { if(!androidRelay.ownsSession()) ancs.serviceChanged(); applyMotor(); }
void onPhoneControl(BLEDevice, BLECharacteristic characteristic) {
  if(androidRelay.ownsSession()) return;
  if(!phone.connected() || !ancs.encrypted() || !phoneBond.authenticated()) return;
  const uint8_t* bytes=characteristic.value();
  if(characteristic.valueLength()!=20 || bytes[0]!=1 || bytes[1]>1) return;
  for(uint8_t i=2;i<20;++i) if(bytes[i]) return;
  if(bytes[1] && !motorReady) return;
  if(!phoneBond.setEnabled(bytes[1]!=0)) return;
  phoneMode=bytes[1]!=0;
  if(phoneMode) phone.enterPhone();
  else { ancs.notifications.setEnabled(false); phone.leavePhone(millis()); }
  applyMotor(); refreshInfo();
}
void openPhoneMode() {
  if(!radioReady || !identityReady || !phoneBond.enabled()) return;
  pauseSensorScanForPhoneAccess();
  phoneMode=true; wasSetup=true; phone.enterPhone();
  phoneBond.allowPairing(false); BLE.setPairable(NO);
  refreshInfo();
  if(!BLE.advertise()) { closeSetup(); logLine("BLE advertising failed"); }
}
void servicePhoneAccess() {
  if(!radioReady || !identityReady || wasSetup || phoneAccessPaused || shutdownPending || household.active()) return;
  const uint32_t now=millis();
  if(phoneAccessAttempted && uint32_t(now-phoneAccessAttemptAt)<1000) return;
  phoneAccessAttempted=true; phoneAccessAttemptAt=now;
  if(phoneBond.enabled()) openPhoneMode(); else openSetup();
}
// The receiver calls this before starting and after finishing a household alert.
void setHouseholdPriority(bool active) {
  phone.setPriorityAlert(active); ancs.notifications.setPriorityAlert(active); androidRelay.notifications.setPriorityAlert(active); applyMotor();
}

void onSensorDiscovered(BLEDevice node) {
  uint8_t bytes[24];
  const int size=node.manufacturerDataLength();
  if(size>24) return;
  if(size>0 && node.manufacturerData(bytes,size)!=size) return;
  const auto name=node.localName();
  sensorInbox.offer(size?bytes:nullptr,size>0?size_t(size):0,name.c_str(),millis(),bootSession);
}
void serviceSensorScan() {
  if(!radioReady || scanActive || household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive() || ancs.discovering()) return;
  const uint32_t now=millis();
  if(scanAttempted && uint32_t(now-scanAttemptAt)<5000) return;
  scanAttempted=true; scanAttemptAt=now;
  BLE.stopScan(); scanActive=BLE.scan(true);
  if(scanActive) {
    // Receive for 20 ms per 100 ms so advertising and phone traffic get airtime.
    scanActive=HCI.leSetScanEnable(false,false)==0 &&
      HCI.leSetScanParameters(0x01,0x00A0,0x0020,0x00,0x00)==0 &&
      HCI.leSetScanEnable(true,false)==0;
    if(!scanActive) BLE.stopScan();
  }
  phone.setConcurrentReceiver(scanActive && SMARTIFY_CONCURRENT_RADIO_VERIFIED);
  eventJournal.setReceiver(scanActive?smartify::ReceiverState::ready:smartify::ReceiverState::recovering);
  refreshInfo(); logLine(scanActive?"RECEIVER scanning":"RECEIVER retry in 5s");
}
void updateHousehold() {
  applySourcePolicy();
  household.tick(eventClock.update(millis()));
  applyMotor();
  wakeAlarm.tick(eventClock.update(millis()),household.active() || phone.previewActive() || phoneAlertActive() || ancs.discovering(),motorReady,(ancs.settings.effectiveSourcesAllowed()&8)!=0);
  const bool priority=household.active() || wakeAlarm.active();
  if(priority!=householdPriority) {
    householdPriority=priority; setHouseholdPriority(householdPriority);
  }
  applyMotor();
  refreshWakeStatus();
}
void receiveSensorEvent() {
  if(ancs.discovering()) return;
  // Apply any queued start before accepting another event that could preempt it.
  updateHousehold();
  smartify::SensorPacket p{}; uint32_t receivedAt=0;
  if(sensorInbox.take(p,&receivedAt)) {
    const uint32_t now=millis(); const uint64_t extended=eventClock.update(now);
    const uint64_t age=uint32_t(now-receivedAt);
    household.receive(p,extended,motorReady,extended>=age?extended-age:0);
  }
  updateHousehold();
}

void initializeRadio() {
  radioReady=BLE.begin();
  if (!radioReady) { BLE.end(); logLine("BLE startup failed; retrying"); return; }
  bootSession=0;
  uint8_t nonce[8]={};
  if (HCI.leRand(nonce)==0) for(uint8_t i=0;i<8;++i) bootSession|=uint64_t(nonce[i])<<(8*i);
  identityReady=sourceID!=0 && bootSession!=0;
  if (!identityReady) { BLE.end(); radioReady=false; return; }
  BLE.setPairable(NO); BLE.setTimeout(1000);
  BLE.setStoreIRK(storePhoneIRK); BLE.setStoreLTK(storePhoneLTK);
  BLE.setGetIRKs(getPhoneIRKs); BLE.setGetLTK(getPhoneLTK);
  ancs.handlers(onPhoneNotification,onPhoneServiceChanged,onPhoneData);
  BLE.setLocalName("Smartify Bracelet"); BLE.setDeviceName("Smartify Bracelet");
  BLE.setAdvertisedService(phoneService);
  BLE.setAdvertisingInterval(160); BLE.setConnectionInterval(12,24);
  phoneService.addCharacteristic(infoCharacteristic);
  phoneService.addCharacteristic(commandCharacteristic);
  phoneService.addCharacteristic(resultCharacteristic);
  phoneService.addCharacteristic(syncControlCharacteristic);
  phoneService.addCharacteristic(syncStatusCharacteristic);
  phoneService.addCharacteristic(syncEventCharacteristic);
  phoneService.addCharacteristic(phoneStatusCharacteristic);
  phoneService.addCharacteristic(phoneControlCharacteristic);
  phoneService.addCharacteristic(alertControlCharacteristic);
  phoneService.addCharacteristic(alertStatusCharacteristic);
  phoneService.addCharacteristic(alertDataCharacteristic);
  phoneService.addCharacteristic(androidRelayCharacteristic);
  phoneService.addCharacteristic(wakeControlCharacteristic);
  phoneService.addCharacteristic(wakeStatusCharacteristic);
  BLE.addService(phoneService);
  BLE.setEventHandler(BLEDiscovered,onSensorDiscovered);
  BLE.setEventHandler(BLEConnected,onConnect);
  BLE.setEventHandler(BLEDisconnected,onDisconnect);
  commandCharacteristic.setEventHandler(BLEWritten,onCommand);
  syncControlCharacteristic.setEventHandler(BLEWritten,onSyncControl);
  phoneControlCharacteristic.setEventHandler(BLEWritten,onPhoneControl);
  alertControlCharacteristic.setEventHandler(BLEWritten,onAlertControl);
  androidRelayCharacteristic.setEventHandler(BLEWritten,onAndroidRelay);
  wakeControlCharacteristic.setEventHandler(BLEWritten,onWakeControl);
  wakeStatusCharacteristic.setEventHandler(BLERead,onWakeRead);
  refreshWakeStatus();
  refreshAndroidRelay();
  refreshAlertSettings();
  clearSyncSnapshot();
  uint8_t zeros[20]={}; resultCharacteristic.writeValue(zeros,sizeof(zeros));
  refreshInfo();
  servicePhoneAccess();
  // Include the radio version in the bench record.
  uint8_t hv=0,lv=0; uint16_t hr=0,m=0,ls=0;
  if (HCI.readLocalVersion(hv,hr,lv,m,ls)==0) {
    char text[96]; snprintf(text,sizeof(text),"Radio HCI revision=%u LMP subversion=%u",hr,ls); logLine(text);
  }
  serviceSensorScan();
}

void serviceStartup() {
  const uint32_t now=millis();
  if(!radioReady) {
    if(uint32_t(now-startupAt)<750 || (radioAttempted && uint32_t(now-radioAttemptAt)<750)) return;
    radioAttempted=true; radioAttemptAt=now;
    initializeRadio();
  }
  if(!radioReady || motorReady || household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive() || ancs.discovering()) return;
  if(motorAttempted && uint32_t(now-motorAttemptAt)<500) return;
  motorAttempted=true; motorAttemptAt=now;
  motorReady=haptic.begin();
  if(!motorReady) { logLine("Motor unavailable; check I2C wiring. Retrying"); return; }
  haptic.useERM(); haptic.selectLibrary(1); haptic.setMode(DRV2605_MODE_INTTRIG);
  haptic.setWaveform(0,14); haptic.setWaveform(1,0); haptic.stop();
  phone.setMotorReady(true); refreshInfo();
  logLine("Motor ready");
}

void startBracelet(uint32_t deviceID) {
  Serial.begin(115200);
  Wire.begin();
  sourceID=deviceID; startupAt=millis();
  phone=smartify::PhoneLink(false,true,smartify::SetupAccess::continuous);
  phoneBond.load();alertBond=currentAlertBond();alertStore.load(alertBond);applySourcePolicy();
}

void setup() {
  // The doorbell prototype uses this same SAMD21 identity word.
  startBracelet(*(const volatile uint32_t*)0x0080A00C);
}

void loop() {
  serviceStartup();
  eventClock.update(millis());
  updateHousehold();
  phone.tick(millis()); ancs.notifications.tick(millis()); androidRelay.notifications.tick(millis()); applyMotor();
  if(wasSetup && phone.mode()!=smartify::Mode::setup && phone.mode()!=smartify::Mode::phone) shutdownPending=true;
  if(shutdownPending && !household.active() && !phoneBond.pending()) {
    const bool resume=phoneMode && phoneBond.enabled();
    closeSetup(); if(resume) openPhoneMode();
  }
  pollSerial();
  servicePhoneAccess();
  if(radioReady) BLE.poll();
  receiveSensorEvent();
  serviceSensorScan();
  phone.tick(millis()); ancs.notifications.tick(millis()); androidRelay.notifications.tick(millis()); applyMotor();
  phoneBond.flush(household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive());
  if(androidRelay.persisted()) {
    phoneMode=phoneBond.enabled();
    if(phoneMode) phone.enterPhone(); else phone.leavePhone(millis());
    refreshInfo();refreshAndroidRelay();
  }
  if(currentAlertBond()!=alertBond) {alertBond=currentAlertBond();alertStore.load(alertBond);}
  updateHousehold();applyPhonePolicy();applyMotor();
  alertStore.flush(household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive());
  updateHousehold();refreshAlertSettings();
  const bool encrypted=ancs.encrypted() && phoneBond.authenticated();
  ancs.tick(millis(),household.active() || wakeAlarm.active() || phone.previewActive(),!androidRelay.ownsSession() && phoneMode && phoneBond.enabled() && phoneBond.desiredEnabled(),encrypted,phoneBond.failed());
  receiveSensorEvent();
  phone.tick(millis()); ancs.notifications.tick(millis()); androidRelay.notifications.tick(millis()); applyMotor(); refreshPhoneStatus();
  diagnostics.flushOne(household.active() || wakeAlarm.active() || phone.previewActive() || phoneAlertActive(),Serial);
}
