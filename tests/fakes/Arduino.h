#pragma once
#include <cstdint>
#include <cstddef>
#include <cstring>
#include <string>
#define ARDUINO_SAMD_NANO_33_IOT 1
#define HEX 16
extern uint32_t testNow;
inline uint32_t millis() { return testNow; }
// SAMD's bool conversion waits 10 ms. A stalled USB transfer may wait 70 ms.
struct SlowSerial {
  unsigned outputCalls=0, boolCalls=0;
  std::string input;
  void begin(int) {}
  explicit operator bool() { ++boolCalls; testNow+=10; return true; }
  int available() { return int(input.size()); }
  int read() { char c=input.front(); input.erase(0,1); return c; }
  template<class T> void print(T) { ++outputCalls; testNow+=70; }
  template<class T> void print(T,int) { ++outputCalls; testNow+=70; }
  template<class T> void println(T) { ++outputCalls; testNow+=70; }
  template<class T> void println(T,int) { ++outputCalls; testNow+=70; }
  void println() { ++outputCalls; testNow+=70; }
};
extern SlowSerial Serial;
