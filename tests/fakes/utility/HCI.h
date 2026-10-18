#pragma once
#include <cstdint>
struct FakeHCI {
  int leRand(uint8_t* p) { for(int i=0;i<8;++i) p[i]=i+1; return 0; }
  int readLocalVersion(uint8_t&,uint16_t&,uint8_t&,uint16_t&,uint16_t&) { return 0; }
};
extern FakeHCI HCI;
