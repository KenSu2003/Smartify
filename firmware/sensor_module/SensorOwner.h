#pragma once
#include <cstdint>
#include <cstring>
namespace smartify {
struct SensorOwner {
  uint32_t magic=0,sequence=0;
  uint8_t address[6]{},irk[16]{},ltk[16]{},enabled=0;
  uint32_t checksum=0;
  uint32_t digest() const {
    uint32_t hash=2166136261u;
    auto add=[&hash](uint8_t b){hash=(hash^b)*16777619u;};
    for(uint8_t i=0;i<4;++i) add(uint8_t(magic>>(8*i)));
    for(uint8_t i=0;i<4;++i) add(uint8_t(sequence>>(8*i)));
    for(auto b:address) add(b);
    for(auto b:irk) add(b);
    for(auto b:ltk) add(b);
    add(enabled); return hash;
  }
  void seal() { checksum=digest(); }
  bool valid() const {
    uint8_t a=0,i=0,l=0;
    for(auto b:address) a|=b;
    for(auto b:irk) i|=b;
    for(auto b:ltk) l|=b;
    return magic==0x53424e31 && sequence!=0 && enabled<=1 && a && i && l && checksum==digest();
  }
  void set(const uint8_t* peer,const uint8_t* identityKey,const uint8_t* linkKey,bool alerts,uint32_t revision) {
    magic=0x53424e31; sequence=revision; enabled=alerts?1:0;
    std::memcpy(address,peer,6); std::memcpy(irk,identityKey,16); std::memcpy(ltk,linkKey,16); seal();
  }
};
}
