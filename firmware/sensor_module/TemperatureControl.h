#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <cstring>
namespace smartify { namespace temperature {
constexpr int16_t kMaxThresholdTenths = 3800;
using Packet = std::array<uint8_t,20>;
struct Configuration { int16_t thresholdTenths=600; bool enabled=true; uint32_t revision=0; bool persisted=false; };
inline uint32_t readLE(const uint8_t* p,unsigned n=4) { uint32_t v=0; for(unsigned i=0;i<n;++i)v|=uint32_t(p[i])<<(8*i);return v; }
inline void writeLE(uint8_t* p,uint32_t v,unsigned n=4) { for(unsigned i=0;i<n;++i)p[i]=uint8_t(v>>(8*i)); }
inline Packet capabilities(uint32_t source) {
  Packet p{};p[0]=1;p[1]=4;writeLE(&p[2],source);writeLE(&p[8],kMaxThresholdTenths,2);
  writeLE(&p[10],1,2);writeLE(&p[12],20,2);p[14]=7;p[15]=1;return p;
}
template<class Storage> class TemperatureControl {
public:
  explicit TemperatureControl(Storage& storage):storage_(storage) { storage_.load(config_); }
  Packet snapshot() const { return result(0,0); }
  Packet receive(const uint8_t* bytes,size_t size,bool authorized) {
    const uint32_t id=bytes && size>=6?readLE(bytes+2):0;
    if(!authorized)return result(4,id);
    if(!bytes || size!=20 || bytes[0]!=1 || bytes[1]!=1 || !id || bytes[12]>1) return result(1,id);
    for(unsigned i=13;i<20;++i)if(bytes[i])return result(1,id);
    const int16_t threshold=int16_t(readLE(bytes+10,2));
    if(threshold<0 || threshold>kMaxThresholdTenths)return result(1,id);
    if(id==lastID_)return std::memcmp(bytes,lastCommand_.data(),20)==0?lastResult_:result(1,id);
    if(id<lastID_)return result(1,id);
    lastID_=id;std::memcpy(lastCommand_.data(),bytes,20);
    if(readLE(bytes+6)!=config_.revision)return lastResult_=result(3,id);
    if(config_.revision==UINT32_MAX)return lastResult_=result(1,id);
    Configuration candidate=config_;candidate.thresholdTenths=threshold;candidate.enabled=bytes[12];
    ++candidate.revision;candidate.persisted=true;
    if(!storage_.save(candidate))return lastResult_=result(2,id);
    config_=candidate;
    if(!config_.enabled)hot_=false;
    else if(valid_)evaluate();
    return lastResult_=result(0,id);
  }
  void disconnected() { lastID_=0;lastCommand_={};lastResult_={}; }
  void sample(int32_t centiC,bool valid,uint32_t now) {
    ++sequence_;sampleTime_=now;sampled_=true;valid_=valid;
    if(valid) { centiC_=centiC;evaluate(); }
  }
  Packet telemetry(uint32_t now,uint8_t code) const {
    Packet p{};p[0]=1;const uint32_t age=sampled_?now-sampleTime_:UINT32_MAX;
    const bool fresh=valid_ && sampled_ && age<=3000;
    p[1]=(fresh?1:4) | (config_.enabled && hot_?2:0);
    writeLE(&p[2],uint32_t(centiC_));writeLE(&p[6],sequence_);writeLE(&p[10],age);
    writeLE(&p[14],config_.revision);p[18]=code;return p;
  }
  // A fault does not clear a previously observed hot condition.
  bool thermalActive(uint32_t) const { return config_.enabled && hot_; }
private:
  Packet result(uint8_t status,uint32_t id) const {
    Packet p{};p[0]=1;p[1]=status;writeLE(&p[2],id);writeLE(&p[6],config_.revision);
    writeLE(&p[10],uint16_t(config_.thresholdTenths),2);p[12]=config_.enabled;p[13]=config_.persisted;return p;
  }
  void evaluate() {
    if(!config_.enabled) { hot_=false;return; }
    const int32_t threshold=int32_t(config_.thresholdTenths)*10;
    if(centiC_>=threshold)hot_=true;
    else if(centiC_<=threshold-200)hot_=false;
  }
  Storage& storage_; Configuration config_{};
  uint32_t lastID_=0,sequence_=0,sampleTime_=0;
  Packet lastCommand_{},lastResult_{};
  int32_t centiC_=0;bool valid_=false,sampled_=false,hot_=false;
};
}}
