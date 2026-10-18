#pragma once
#include "Arduino.h"
#include <array>
enum { BLERead=1, BLEWrite=2, BLENotify=4, BLEConnected=1, BLEDisconnected=2, BLEWritten=3 };
struct BLEDevice {};
struct BLECharacteristic {
  std::array<uint8_t,32> data{}; size_t length=0;
  BLECharacteristic(const char*,int,int,bool) {}
  int writeValue(const uint8_t* p,size_t n) { std::memcpy(data.data(),p,n); length=n; return 1; }
  int readValue(uint8_t* p,size_t n) { size_t size=length<n?length:n; std::memcpy(p,data.data(),size); return int(size); }
  void setEventHandler(int,void(*)(BLEDevice,BLECharacteristic)) {}
};
struct BLEService {
  explicit BLEService(const char*) {}
  void addCharacteristic(BLECharacteristic&) {}
};
struct FakeBLE {
  bool linked=false;
  bool begin() { return true; }
  void end() {}
  void setLocalName(const char*) {}
  void setDeviceName(const char*) {}
  void setAdvertisedService(BLEService&) {}
  void setAdvertisingInterval(int) {}
  void setConnectionInterval(int,int) {}
  void addService(BLEService&) {}
  void setEventHandler(int,void(*)(BLEDevice)) {}
  bool advertise() { return true; }
  void stopAdvertise() {}
  bool connected() { return linked; }
  void disconnect() { linked=false; }
  void poll() {}
};
extern FakeBLE BLE;
