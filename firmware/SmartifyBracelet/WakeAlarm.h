#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <cstring>
namespace smartify {
struct WakeAlarmRecord {
  uint32_t magic=0, revision=0, utc=0, checksum=0;
  uint32_t hash() const {
    uint32_t h=2166136261u;
    for(uint32_t v:{magic,revision,utc})for(unsigned i=0;i<4;++i)h=(h^uint8_t(v>>(8*i)))*16777619u;
    return h;
  }
  void seal() {magic=0x53415731u;checksum=hash();}
  bool valid() const {return magic==0x53415731u && checksum==hash() && (!utc || validTime(utc));}
  static bool validTime(uint32_t t) {return t>=1704067200u && t<4102444800u;}
};
template<class Storage> class WakeAlarm {
public:
  using Packet=std::array<uint8_t,20>;
  explicit WakeAlarm(Storage& storage):storage_(storage) {record_=storage_.load();if(!record_.valid()){record_={};record_.seal();}}
  void connect() {connected_=true;highest_=0;next_=0;for(auto& c:cache_)c=Cached{};op_=result_=0;request_=0;}
  void disconnect() {connected_=false;}
  bool control(const uint8_t* b,size_t size,uint64_t now,bool blocked) {
    if(!connected_ || !b || size!=20 || !read(b+2))return false;
    const uint32_t id=read(b+2);op_=b[1];request_=id;
    for(const auto& c:cache_)if(c.id==id){result_=std::memcmp(c.bytes.data(),b,20)?1:c.result;return true;}
    if(id<=highest_){result_=1;return true;}
    highest_=id;result_=0;
    const uint32_t expected=read(b+6),value=read(b+10);
    bool reserved=false;for(unsigned i=14;i<20;++i)reserved|=b[i]!=0;
    if(b[0]!=1 || b[1]<1 || b[1]>3 || reserved || (b[1]==1 && expected) || (b[1]==3 && value))result_=1;
    else if(blocked || active_)result_=3;
    else if(b[1]==1) {
      if(!WakeAlarmRecord::validTime(value))result_=1;
      else if(record_.utc && record_.utc<=value && !persist(0)){clockValid_=false;result_=5;}
      else {anchorUTC_=value;anchorMS_=now;clockValid_=true;}
    } else if(expected!=record_.revision)result_=2;
    else if(b[1]==3) {if(record_.utc && !persist(0))result_=5;}
    else if(!clockValid_)result_=4;
    else if(!WakeAlarmRecord::validTime(value) || value<=utc(now) || uint64_t(value)-utc(now)>604800u)result_=1;
    else if(!persist(value))result_=5;
    auto& slot=cache_[next_];slot.id=id;slot.result=result_;std::memcpy(slot.bytes.data(),b,20);next_=(next_+1)%cache_.size();
    return true;
  }
  void tick(uint64_t now,bool blocked,bool motorReady,bool allowed) {
    allowed_=allowed;
    if(active_) {
      if(blocked || !motorReady || !allowed || now-start_>=5000) {active_=motor_=false;return;}
      const uint64_t elapsed=now-start_;const uint32_t cycle=uint32_t(elapsed/600);
      const bool on=elapsed%600<300;
      if(on && (!motor_ || cycle!=cycle_))++trigger_;
      motor_=on;cycle_=cycle;return;
    }
    motor_=false;
    if(!clockValid_ || !record_.utc || utc(now)<record_.utc || blocked)return;
    const bool timely=uint64_t(utc(now))-record_.utc<=30;
    // Persist consumption before motor output so a restart cannot replay it.
    if(now<retryAfter_)return;
    if(!persist(0)){result_=5;retryAfter_=now+1000;return;}
    retryAfter_=0;
    if(timely && motorReady && allowed){active_=motor_=true;start_=now;cycle_=0;++trigger_;}
  }
  Packet status(uint64_t now) const {
    Packet p{};p[0]=1;p[1]=result_;p[2]=op_;p[3]=(clockValid_?1:0)|(record_.utc?2:0)|(active_?4:0)|(allowed_?8:0);
    put(p,4,request_);put(p,8,record_.revision);put(p,12,utc(now));put(p,16,record_.utc);return p;
  }
  bool active() const {return active_;}
  bool motorOn() const {return motor_;}
  uint32_t motorTrigger() const {return trigger_;}
private:
  struct Cached {uint32_t id=0;uint8_t result=0;Packet bytes{};};
  uint32_t utc(uint64_t now) const {
    if(!clockValid_ || now<anchorMS_)return 0;
    const uint64_t seconds=uint64_t(anchorUTC_)+(now-anchorMS_)/1000;
    return seconds<=UINT32_MAX?uint32_t(seconds):UINT32_MAX;
  }
  bool persist(uint32_t value) {
    if(record_.revision==UINT32_MAX)return false;
    auto next=record_;next.utc=value;++next.revision;next.seal();
    if(!storage_.save(next))return false;
    record_=next;return true;
  }
  static uint32_t read(const uint8_t* b){return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24;}
  static void put(Packet& p,size_t at,uint32_t v){for(unsigned i=0;i<4;++i)p[at+i]=uint8_t(v>>(8*i));}
  Storage& storage_;WakeAlarmRecord record_{};std::array<Cached,8> cache_{};size_t next_=0;
  uint32_t highest_=0,request_=0,anchorUTC_=0,trigger_=0,cycle_=0;
  uint64_t anchorMS_=0,start_=0,retryAfter_=0;
  uint8_t result_=0,op_=0;
  bool connected_=false,clockValid_=false,active_=false,motor_=false,allowed_=true;
};
}
