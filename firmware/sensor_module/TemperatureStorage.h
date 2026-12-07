#pragma once
#include "TemperatureControl.h"
namespace smartify { namespace temperature {
struct TemperatureRecord { uint8_t bytes[20]{}; };
template<class Flash> class TemperatureStorage {
public:
  explicit TemperatureStorage(Flash& flash):flash_(flash) {}
  bool load(Configuration& c) {
    const auto a=flash_.read(0),b=flash_.read(1);const bool av=valid(a),bv=valid(b);
    if(!av && !bv) { slot_=0;revision_=0;return false; }
    slot_=bv && (!av || readLE(b.bytes+4)>readLE(a.bytes+4))?1:0;
    const auto& r=slot_?b:a;revision_=readLE(r.bytes+4);
    c.revision=revision_;c.thresholdTenths=int16_t(readLE(r.bytes+8,2));c.enabled=r.bytes[10];c.persisted=true;return true;
  }
  bool save(const Configuration& c) {
    if(!c.persisted || !c.revision || c.revision<=revision_ || c.thresholdTenths<0 || c.thresholdTenths>kMaxThresholdTenths)return false;
    TemperatureRecord r{};writeLE(r.bytes,0x544D5031);writeLE(r.bytes+4,c.revision);
    writeLE(r.bytes+8,uint16_t(c.thresholdTenths),2);r.bytes[10]=c.enabled;r.bytes[11]=1;
    writeLE(r.bytes+16,digest(r));const unsigned next=1-slot_;flash_.write(next,r);
    const auto check=flash_.read(next);
    if(!valid(check) || std::memcmp(check.bytes,r.bytes,20))return false;
    slot_=next;revision_=c.revision;return true;
  }
private:
  static uint32_t digest(const TemperatureRecord& r) { uint32_t h=2166136261u;for(unsigned i=0;i<16;++i)h=(h^r.bytes[i])*16777619u;return h; }
  static bool valid(const TemperatureRecord& r) {
    if(readLE(r.bytes)!=0x544D5031 || !readLE(r.bytes+4) || readLE(r.bytes+8,2)>kMaxThresholdTenths || r.bytes[10]>1 || r.bytes[11]!=1)return false;
    for(unsigned i=12;i<16;++i)if(r.bytes[i])return false;
    return readLE(r.bytes+16)==digest(r);
  }
  Flash& flash_;unsigned slot_=0;uint32_t revision_=0;
};
}}
