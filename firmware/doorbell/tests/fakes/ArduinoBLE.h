#pragma once
#include <array>
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <cstring>

enum { LOW, HIGH, OUTPUT, INPUT_PULLUP };
enum { BLEFlagsGeneralDiscoverable = 2, BLEFlagsBREDRNotSupported = 4 };
uint32_t millis();
void pinMode(uint8_t pin, int mode);
int digitalRead(uint8_t pin);
void digitalWrite(uint8_t pin, int value);
struct SerialPort {
  void begin(int) {}
  explicit operator bool() const { return false; }
  void print(const char*) {}
  void println(uint32_t) {}
};
extern SerialPort Serial;
struct BLEAdvertisingData {
  std::array<uint8_t,24> payload{};
  void setFlags(int) {}
  void setLocalName(const char*) {}
  void setManufacturerData(const uint8_t* data, size_t size) {
    assert(size == payload.size());
    std::memcpy(payload.data(), data, size);
  }
};
struct TestRadio {
  BLEAdvertisingData advertisement;
  bool begin() { return true; }
  void end() {}
  void setConnectable(bool) {}
  void setAdvertisingInterval(int) {}
  void poll() {}
  void stopAdvertise() {}
  void setAdvertisingData(const BLEAdvertisingData& data) { advertisement = data; }
  void setScanResponseData(const BLEAdvertisingData&) {}
  bool advertise() { return true; }
};
extern TestRadio BLE;
