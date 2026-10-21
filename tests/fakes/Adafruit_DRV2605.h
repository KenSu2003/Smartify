#pragma once
#define DRV2605_MODE_INTTRIG 0
#include <vector>
#include <utility>
#include "Arduino.h"
// Fake only the I2C boundary; record actual calls made by the production sketch.
struct Adafruit_DRV2605 {
  std::vector<std::pair<uint32_t,bool>> transitions;
  unsigned beginCalls=0, beginFailures=0;
  bool begin() { ++beginCalls; if(beginFailures) { --beginFailures; return false; } return true; }
  void useERM() {}
  void selectLibrary(int) {}
  void setMode(int) {}
  void setWaveform(int,int) {}
  void go() { transitions.emplace_back(testNow,true); }
  void stop() { transitions.emplace_back(testNow,false); }
};
