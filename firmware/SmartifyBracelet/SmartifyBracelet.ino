// Smartify phone-link firmware for connection and motor bench tests.
// Patterns: bracelet@b21bfe6. Motor: ERM / library 1 / effect 14.
#include <Arduino.h>
#include <Wire.h>
#include <ArduinoBLE.h>
#include <utility/HCI.h>  // Pinned ArduinoBLE 1.4.1, also used by the team's doorbell.
#include <Adafruit_DRV2605.h>
#include "PhoneLink.h"
#include "DeferredDiagnostics.h"
#include "EventJournal.h"

#if !defined(ARDUINO_SAMD_NANO_33_IOT)
#error "This adapter is for Arduino Nano 33 IoT only. Verify board, motor, and wiring before porting."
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
smartify::EventJournal eventJournal;
smartify::ExtendedMillis eventClock;
Adafruit_DRV2605 haptic;
smartify::PhoneLink phone(false);
smartify::DeferredDiagnostics diagnostics;
bool radioReady=false, motorReady=false, identityReady=false, motorWasOn=false;
bool shutdownPending=false, wasSetup=false, serialWasOpen=false;
uint32_t sourceID=0;
uint32_t motorWasTrigger=0;
uint64_t bootSession=0;
char serialLine[16];
size_t serialLength=0;
bool serialOverflow=false;

void logLine(const char* text) { diagnostics.line(text); }

void applyMotor() {
  const bool on=motorReady && phone.motorOn();
  const uint32_t trigger=phone.motorTrigger();
  if (on==motorWasOn && (!on || trigger==motorWasTrigger)) return;
  if (motorWasOn) haptic.stop();
  if (on) haptic.go();
  motorWasOn=on;
  motorWasTrigger=trigger;
  logLine(on?"MOTOR trigger":"MOTOR stop");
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
  if (phone.connected() && phone.mode()==smartify::Mode::setup) {
    eventJournal.control(bytes,length>0?size_t(length):0,bootSession,eventClock.update(millis()));
  } else eventJournal.clearSnapshot();
  syncStatusCharacteristic.writeValue(eventJournal.snapshotBytes().data(),20);
  syncEventCharacteristic.writeValue(eventJournal.eventBytes().data(),20);
  phone.tick(millis()); applyMotor();
}

void onConnect(BLEDevice) {
  clearSyncSnapshot();
  if (!phone.connect(millis())) { shutdownPending=true; return; }
  logLine("PHONE connected; sensor receiver unavailable");
}

void onDisconnect(BLEDevice) {
  clearSyncSnapshot();
  phone.disconnect(); applyMotor(); shutdownPending=true;
  logLine("PHONE disconnected; preview cleared");
}

void onCommand(BLEDevice, BLECharacteristic characteristic) {
  uint8_t bytes[21];
  const int size=characteristic.readValue(bytes,sizeof(bytes));
  auto reply=phone.command(bytes,size>0?size_t(size):0,millis());
  applyMotor();
  if (reply.available) resultCharacteristic.writeValue(reply.bytes.data(),reply.bytes.size());
  // Enqueue only: USB transmission is deferred until the preview has stopped.
  logPacket("COMMAND",bytes,size>0?size_t(size):0);
  if (reply.available) logPacket("RESULT",reply.bytes.data(),reply.bytes.size());
}

void closeSetup() {
  clearSyncSnapshot();
  phone.disconnect(); applyMotor();
  if (radioReady) {
    BLE.stopAdvertise();
    if (BLE.connected()) BLE.disconnect();
    // Some stacks resume advertising after disconnect; explicitly stop again.
    BLE.stopAdvertise(); refreshInfo();
  }
  shutdownPending=false; wasSetup=false;
  logLine("SETUP closed; motor stopped; sensor recovery pending integration");
}

void openSetup() {
  if (!radioReady || !identityReady) {
    logLine("SETUP unavailable: check BLE startup and identity"); return;
  }
  if (!phone.enterSetup(millis())) { logLine("SETUP unchanged: already open or priority alert active"); return; }
  // Clear the initial Result before connecting; notify after receiving a command.
  uint8_t zeros[20]={}; resultCharacteristic.writeValue(zeros,sizeof(zeros));
  refreshInfo();
  if (!BLE.advertise()) { closeSetup(); logLine("BLE advertising failed"); return; }
  wasSetup=true;
  logLine("SETUP open: scan now (30s idle / 60s total)");
}

void printStatus() {
  logLine("Smartify phone-link BENCH | Nano 33 IoT | no sensor reception");
  char text[96]; snprintf(text,sizeof(text),"source=%08lX",static_cast<unsigned long>(sourceID)); logLine(text);
  snprintf(text,sizeof(text),"radio=%s motor=%s identity=%s",radioReady?"ready":"failed",
           motorReady?"initialized":"unavailable",identityReady?"ready":"failed"); logLine(text);
  logLine("Commands: setup, exit, status (newline). Nothing vibrates on boot.");
}

void pollSerial() {
  // Serial.available/read are nonblocking; Serial's bool conversion is not.
  if (!phone.previewActive()) {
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
        else if (!strcmp(serialLine,"exit")) closeSetup();
        else if (!strcmp(serialLine,"status")) printStatus();
        else if (serialLength) logLine("Unknown command. Use setup, exit, or status.");
      } else logLine("Command too long; ignored");
      serialLength=0; serialOverflow=false;
    } else if (serialLength<sizeof(serialLine)-1) serialLine[serialLength++]=c;
    else serialOverflow=true;
  }
}

void setup() {
  Serial.begin(115200); // Continue startup while the terminal connects.
  Wire.begin();
  motorReady=haptic.begin();
  if (motorReady) {
    haptic.useERM(); haptic.selectLibrary(1); haptic.setMode(DRV2605_MODE_INTTRIG);
    haptic.setWaveform(0,14); haptic.setWaveform(1,0); haptic.stop();
  }
  phone=smartify::PhoneLink(motorReady);
  // The same SAMD21 identity word is used by the existing doorbell prototype.
  // Check for duplicate source IDs during device enrollment.
  sourceID=*(const volatile uint32_t*)0x0080A00C;
  radioReady=BLE.begin();
  if (!radioReady) return;
  uint8_t nonce[8]={};
  if (HCI.leRand(nonce)==0) for(uint8_t i=0;i<8;++i) bootSession|=uint64_t(nonce[i])<<(8*i);
  identityReady=sourceID!=0 && bootSession!=0;
  if (!identityReady) { BLE.end(); radioReady=false; return; }
  BLE.setLocalName("Smartify Bracelet"); BLE.setDeviceName("Smartify Bracelet");
  BLE.setAdvertisedService(phoneService);
  BLE.setAdvertisingInterval(160); BLE.setConnectionInterval(12,24);
  phoneService.addCharacteristic(infoCharacteristic);
  phoneService.addCharacteristic(commandCharacteristic);
  phoneService.addCharacteristic(resultCharacteristic);
  phoneService.addCharacteristic(syncControlCharacteristic);
  phoneService.addCharacteristic(syncStatusCharacteristic);
  phoneService.addCharacteristic(syncEventCharacteristic);
  BLE.addService(phoneService);
  BLE.setEventHandler(BLEConnected,onConnect);
  BLE.setEventHandler(BLEDisconnected,onDisconnect);
  commandCharacteristic.setEventHandler(BLEWritten,onCommand);
  syncControlCharacteristic.setEventHandler(BLEWritten,onSyncControl);
  clearSyncSnapshot();
  uint8_t zeros[20]={}; resultCharacteristic.writeValue(zeros,sizeof(zeros));
  refreshInfo();
  // Include the radio version in the bench record.
  uint8_t hv=0,lv=0; uint16_t hr=0,m=0,ls=0;
  if (HCI.readLocalVersion(hv,hr,lv,m,ls)==0) {
    char text[96]; snprintf(text,sizeof(text),"Radio HCI revision=%u LMP subversion=%u",hr,ls); logLine(text);
  }
}

void loop() {
  eventClock.update(millis());
  phone.tick(millis()); applyMotor();
  if (wasSetup && phone.mode()!=smartify::Mode::setup) shutdownPending=true;
  if (shutdownPending) closeSetup();
  pollSerial();
  if (radioReady) BLE.poll(); // Process pending peripheral events.
  phone.tick(millis()); applyMotor();
  if (wasSetup && phone.mode()!=smartify::Mode::setup) shutdownPending=true;
  if (shutdownPending) closeSetup();
  diagnostics.flushOne(phone.previewActive(),Serial);
}
