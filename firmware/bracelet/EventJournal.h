#pragma once
#include <array>
#include <cstdint>
#include <cstddef>
#include <limits>
namespace smartify {
class ExtendedMillis {
public:
  uint64_t update(uint32_t now) { elapsed_+=uint32_t(now-last_); last_=now; return elapsed_; }
private:
  uint32_t last_=0;
  uint64_t elapsed_=0;
};
enum class ReceiverState : uint8_t { unavailable=0, recovering=1, ready=2, offline=3 };
class EventJournal {
public:
  using Packet=std::array<uint8_t,20>;
  bool record(uint32_t source,uint64_t sourceBoot,uint32_t eventID,uint8_t kind,uint8_t outcome,uint64_t nowMS) {
    if (!source || !sourceBoot || !eventID || kind<1 || kind>3 || outcome>2) return false;
    for (const auto& e:events_) if (e.sequence && e.source==source && e.sourceBoot==sourceBoot && e.eventID==eventID) return false;
    if (sequence_==std::numeric_limits<uint32_t>::max()) { exhausted_=true; return false; }
    Event& e=events_[next_]; e.source=source; e.sourceBoot=sourceBoot; e.eventID=eventID;
    e.kind=kind; e.outcome=outcome; e.time=nowMS; e.sequence=++sequence_;
    next_=(next_+1)%events_.size();
    if (count_<events_.size()) ++count_; else overwritten_=true;
    return true;
  }
  void setReceiver(ReceiverState state) { receiver_=state; }
  void clearSnapshot() { header_={}; selected_={}; snapshotID_=0; snapshotBoot_=0; frozenCount_=0; }
  bool control(const uint8_t* b,size_t size,uint64_t boot,uint64_t nowMS) {
    if (!b || size!=20 || b[0]!=1 || !read(b+2,4) || !boot || read(b+6,8)!=boot || b[18] || b[19]) return invalid();
    const uint32_t id=uint32_t(read(b+2,4)), sequence=uint32_t(read(b+14,4));
    if (b[1]==1 && sequence==0) {
      clearSnapshot(); snapshotID_=id; snapshotBoot_=boot; frozenCount_=count_;
      header_[0]=1; header_[1]=uint8_t(receiver_); put(header_,2,id,4); put(header_,6,boot,8);
      header_[14]=uint8_t(count_); header_[15]=(overwritten_?1:0)|(exhausted_?2:0); put(header_,16,sequence_,4);
      for(size_t i=0;i<count_;++i) {
        const auto& e=events_[(next_+events_.size()-count_+i)%events_.size()];
        Packet p{}; p[0]=1; p[1]=e.kind; p[2]=e.outcome; put(p,4,e.sequence,4); put(p,8,e.source,4);
        const uint64_t age=nowMS>=e.time?(nowMS-e.time)/1000:0;
        put(p,12,age>UINT32_MAX?UINT32_MAX:age,4); put(p,16,e.eventID,4); frozen_[i]=p;
      }
      return true;
    }
    if (b[1]==2 && id==snapshotID_ && boot==snapshotBoot_ && sequence) {
      for(size_t i=0;i<frozenCount_;++i) if(read(frozen_[i].data()+4,4)==sequence) { selected_=frozen_[i]; return true; }
    }
    return invalid();
  }
  Packet revisionBytes(uint64_t boot) const {
    Packet bytes{}; bytes[0]=1; bytes[1]=uint8_t(receiver_);
    put(bytes,4,boot,8); put(bytes,12,sequence_,4); return bytes;
  }
  const Packet& snapshotBytes() const { return header_; }
  const Packet& eventBytes() const { return selected_; }
private:
  struct Event {
    uint64_t sourceBoot=0,time=0;
    uint32_t sequence=0,source=0,eventID=0;
    uint8_t kind=0,outcome=0;
  };
  static uint64_t read(const uint8_t* b,size_t n) { uint64_t value=0; for(size_t i=0;i<n;++i) value|=uint64_t(b[i])<<(8*i); return value; }
  static void put(Packet& b,size_t offset,uint64_t value,size_t n) { for(size_t i=0;i<n;++i) b[offset+i]=uint8_t(value>>(8*i)); }
  bool invalid() { clearSnapshot(); return false; }
  std::array<Event,32> events_{};
  std::array<Packet,32> frozen_{};
  Packet header_{},selected_{};
  size_t next_=0,count_=0,frozenCount_=0;
  uint32_t sequence_=0,snapshotID_=0;
  uint64_t snapshotBoot_=0;
  bool overwritten_=false,exhausted_=false;
  ReceiverState receiver_=ReceiverState::unavailable;
};
}
