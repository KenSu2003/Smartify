#pragma once
#include <cstdint>
struct FakeHCI {
  uint16_t scanInterval=0,scanWindow=0;
  unsigned scanConfigFailures=0,scanEnableFailures=0,scanStarts=0;
  int leSetScanEnable(uint8_t enabled,uint8_t) {
    if(enabled) { ++scanStarts; if(scanEnableFailures) { --scanEnableFailures; return 1; } }
    return 0;
  }
  int leSetScanParameters(uint8_t,uint16_t interval,uint16_t window,uint8_t,uint8_t) {
    if(scanConfigFailures) { --scanConfigFailures; return 1; }
    scanInterval=interval; scanWindow=window; return 0;
  }
  int leRand(uint8_t* p) { for(int i=0;i<8;++i) p[i]=i+1; return 0; }
  int readLocalVersion(uint8_t&,uint16_t&,uint8_t&,uint16_t&,uint16_t&) { return 0; }
};
extern FakeHCI HCI;
