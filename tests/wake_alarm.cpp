#include "../firmware/SmartifyBracelet/WakeAlarm.h"
#include <cassert>
#include <cstdio>
#include <cstring>
using namespace smartify;
struct MemoryStorage {
  WakeAlarmRecord saved{}; bool fails=false; unsigned writes=0;
  WakeAlarmRecord load() const { return saved; }
  bool save(const WakeAlarmRecord& record) { ++writes; if(fails)return false; saved=record; return true; }
};
using Alarm=WakeAlarm<MemoryStorage>;
static constexpr uint32_t epoch=1793822400u;
static uint32_t read32(const uint8_t* b) { return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24; }
static void put(std::array<uint8_t,20>& p,size_t at,uint32_t v) { for(unsigned i=0;i<4;++i)p[at+i]=uint8_t(v>>(8*i)); }
static std::array<uint8_t,20> packet(uint8_t op,uint32_t id,uint32_t revision=0,uint32_t utc=0) {
  std::array<uint8_t,20> p{};p[0]=1;p[1]=op;put(p,2,id);put(p,6,revision);put(p,10,utc);return p;
}
static uint8_t send(Alarm& a,uint8_t op,uint32_t id,uint32_t rev,uint32_t utc,uint64_t now=0,bool busy=false) {
  auto p=packet(op,id,rev,utc);assert(a.control(p.data(),p.size(),now,busy));return a.status(now)[1];
}
static void sync(Alarm& a,uint64_t now=0) { assert(send(a,1,1,0,epoch,now)==0); }
static void setReadFireAndDisconnect() {
  MemoryStorage s;Alarm a(s);a.connect();
  assert(!(a.status(0)[3]&1));assert(send(a,2,1,0,epoch+10)==4);
  assert(send(a,1,2,0,epoch)==0);assert(send(a,2,3,0,epoch+10)==0);
  auto p=a.status(0);assert(p[3]&2);assert(read32(p.data()+16)==epoch+10);assert(s.writes==1);
  a.disconnect();a.tick(9999,false,true,true);assert(!a.active());
  a.tick(10000,false,true,true);assert(a.active()&&a.motorOn());assert(s.writes==2);
  assert(!(a.status(10000)[3]&2));a.tick(10300,false,true,true);assert(!a.motorOn());
  a.tick(10600,false,true,true);assert(a.motorOn());a.tick(15000,false,true,true);assert(!a.active());
  a.tick(20000,false,true,true);assert(!a.active());
  Alarm restarted(s);restarted.connect();assert(send(restarted,1,1,0,epoch+5)==0);
  restarted.tick(10000,false,true,true);assert(!restarted.active());
}
static void cancellationAndFailures() {
  MemoryStorage s;Alarm a(s);a.connect();sync(a);assert(send(a,2,2,0,epoch+10)==0);
  s.fails=true;assert(send(a,3,3,1,0)==5);assert(a.status(0)[3]&2);
  assert(send(a,2,4,1,epoch+20)==5);assert(read32(a.status(0).data()+16)==epoch+10);
  s.fails=false;assert(send(a,3,5,1,0)==0);assert(!(a.status(0)[3]&2));
  a.tick(20000,false,true,true);assert(!a.active());
  assert(send(a,2,6,2,epoch+30,20000)==0);s.fails=true;
  a.tick(30000,false,true,true);assert(!a.active());assert(a.status(30000)[1]==5);
  const auto attempts=s.writes;for(uint64_t t=30001;t<31000;++t)a.tick(t,false,true,true);assert(s.writes==attempts);
  s.fails=false;a.tick(31000,false,true,true);assert(a.active());
}
static void validationAndIdempotence() {
  MemoryStorage s;Alarm a(s);a.connect();sync(a);
  assert(send(a,2,2,0,epoch+10)==0);assert(send(a,2,2,0,epoch+10)==0);assert(s.writes==1);
  assert(send(a,2,2,0,epoch+20)==1);assert(send(a,2,3,0,epoch+20)==2);
  assert(send(a,2,4,1,epoch)==1);assert(send(a,2,5,1,epoch+20,0,true)==3);
  auto p=packet(2,6,1,epoch+20);p[19]=1;assert(a.control(p.data(),20,0,false));assert(a.status(0)[1]==1);
  p=packet(2,7,1,epoch+20);assert(!a.control(p.data(),19,0,false));assert(!a.control(p.data(),21,0,false));
  assert(read32(a.status(0).data()+16)==epoch+10);
  a.disconnect();assert(!a.control(p.data(),20,0,false));
}
static void rebootClockAndExpiry() {
  MemoryStorage s;Alarm a(s);a.connect();sync(a);assert(send(a,2,2,0,epoch+10)==0);
  Alarm b(s);b.connect();b.tick(50000,false,true,true);assert(!b.active());assert(!(b.status(0)[3]&1));
  assert(b.status(0)[3]&2);assert(send(b,1,1,0,epoch+20)==0);assert(!(b.status(0)[3]&2));
  b.tick(60000,false,true,true);assert(!b.active());
  Alarm c(s);c.connect();sync(c,UINT32_MAX-1000ull);assert(send(c,2,2,2,epoch+10,UINT32_MAX-1000ull)==0);
  c.tick(UINT32_MAX+9000ull,false,true,true);assert(c.active());
}
static void failedForwardSyncCannotReplayExpiredAlarm() {
  MemoryStorage s;Alarm a(s);a.connect();sync(a);assert(send(a,2,2,0,epoch+10)==0);
  s.fails=true;assert(send(a,1,3,0,epoch+3600)==5);
  assert(!(a.status(0)[3]&1));
  s.fails=false;a.tick(10000,false,true,true);assert(!a.active());
  assert(send(a,1,4,0,epoch+3610,10000)==0);assert(!(a.status(10000)[3]&2));
}
static void priorityAndSourcePolicy() {
  MemoryStorage s;Alarm a(s);a.connect();sync(a);assert(send(a,2,2,0,epoch+10)==0);
  a.tick(10000,true,true,true);assert(!a.active());a.tick(15000,false,true,true);assert(a.active());
  a.tick(15100,true,true,true);assert(!a.active());a.tick(17000,false,true,true);assert(!a.active());
  assert(send(a,2,3,2,epoch+20,17000)==0);a.tick(20000,false,true,false);assert(!a.active());assert(!(a.status(20000)[3]&2));
  assert(send(a,2,4,4,epoch+25,20000)==0);a.tick(25000,true,true,true);a.tick(60000,false,true,true);assert(!a.active());assert(!(a.status(60000)[3]&2));
}
int main() {
  failedForwardSyncCannotReplayExpiredAlarm();setReadFireAndDisconnect();cancellationAndFailures();validationAndIdempotence();rebootClockAndExpiry();priorityAndSourcePolicy();
  std::puts("PASS: stored wake-up alarm, cancellation, clock reset, flash failures, duplicates, priority and elapsed time");
}
