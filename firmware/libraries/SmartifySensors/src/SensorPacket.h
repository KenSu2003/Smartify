#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
namespace smartify {
struct SensorPacket {
  uint8_t kind;
  uint32_t source;
  uint64_t boot;
  uint32_t id;
  bool valid() const { return kind<=3 && source && boot && (kind==0 || id); }
  std::array<uint8_t,24> encode() const {
    std::array<uint8_t,24> b{{255,255,'S','F',1,kind}};
    put(b.data()+6,source,4); put(b.data()+10,boot,8); put(b.data()+18,id,4); return b;
  }
  static bool decode(const uint8_t* b,size_t size,SensorPacket& out) {
    if(!b || size!=24 || b[0]!=255 || b[1]!=255 || b[2]!='S' || b[3]!='F' || b[4]!=1 || b[22] || b[23]) return false;
    SensorPacket p{b[5],uint32_t(read(b+6,4)),read(b+10,8),uint32_t(read(b+18,4))};
    if(!p.valid()) return false;
    out=p; return true;
  }
private:
  static void put(uint8_t* b,uint64_t v,size_t n) { for(size_t i=0;i<n;++i) b[i]=uint8_t(v>>(8*i)); }
  static uint64_t read(const uint8_t* b,size_t n) { uint64_t v=0; for(size_t i=0;i<n;++i) v|=uint64_t(b[i])<<(8*i); return v; }
};
}
