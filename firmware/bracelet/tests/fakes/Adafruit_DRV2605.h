#pragma once
#define DRV2605_MODE_INTTRIG 0
#include <vector>
#include <utility>
#include "Arduino.h"
struct Adafruit_DRV2605 {
  std::vector<std::pair<uint32_t,bool>> transitions;
  std::vector<std::pair<int,int>> waveforms;
  unsigned beginCalls=0, beginFailures=0;
  bool begin() { ++beginCalls; if(beginFailures) { --beginFailures; return false; } return true; }
  void useERM() {}
  void selectLibrary(int) {}
  void setMode(int) {}
  void setWaveform(int slot,int effect) { waveforms.emplace_back(slot,effect); }
  void go() { transitions.emplace_back(testNow,true); }
  void stop() { transitions.emplace_back(testNow,false); }
};
