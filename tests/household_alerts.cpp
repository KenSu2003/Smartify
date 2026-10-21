#include "../firmware/SmartifyBracelet/HouseholdAlerts.h"
#include <cstdio>
#include <cstdlib>
#include <algorithm>
using namespace smartify;
#define CHECK(x) do { if(!(x)) { std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
static SensorPacket event(uint8_t kind,uint32_t id=1,uint64_t boot=9) { return SensorPacket{kind,42,boot,id}; }
static EventJournal::Packet snapshot(EventJournal& j,uint32_t sequence=0,uint64_t now=20000) {
  uint8_t b[20]={1,1,1,0,0,0,9}; j.control(b,20,9,now);
  if(!sequence) return j.snapshotBytes();
  b[1]=2; for(int i=0;i<4;++i) b[14+i]=uint8_t(sequence>>(8*i));
  CHECK(j.control(b,20,9,now)); return j.eventBytes();
}
int main() {
  const uint8_t fixture[24]={255,255,'S','F',1,1,42,0,0,0,9,0,0,0,0,0,0,0,1,0,0,0,0,0};
  SensorPacket p{}; CHECK(SensorPacket::decode(fixture,24,p)); CHECK(p.kind==1 && p.source==42 && p.boot==9 && p.id==1);
  auto encoded=event(1).encode(); CHECK(std::equal(encoded.begin(),encoded.end(),fixture));
  for(size_t n=0;n<24;++n) CHECK(!SensorPacket::decode(fixture,n,p));
  for(int offset: {0,2,4,5,6,10,18,22}) {
    auto b=event(1).encode(); b[offset]=offset==5?4:0; if(offset==22) b[offset]=1;
    CHECK(!SensorPacket::decode(b.data(),b.size(),p));
  }
  CHECK(!SensorPacket::decode(nullptr,24,p));
  // Wrong rhythm, duty cycle or missing stop produces a different motor trace.
  for(uint8_t kind=1;kind<=3;++kind) {
    EventJournal j; HouseholdAlerts h(j); CHECK(h.receive(event(kind),0,true));
    const unsigned period=kind==1?300:kind==2?150:600;
    for(unsigned t=0;t<5000;++t) { h.tick(t); CHECK(h.active()); CHECK(h.motorOn()==(t%period<period/2)); }
    CHECK(!h.receive(event(kind),4999,true));
    h.tick(5000); CHECK(!h.active() && !h.motorOn());
    CHECK(snapshot(j)[14]==1 && snapshot(j,1)[2]==1);
  }
  // Reordered counters and retransmissions cannot replay; a new boot can.
  EventJournal j; HouseholdAlerts h(j);
  CHECK(h.receive(event(3,5),0,true)); CHECK(!h.receive(event(3,4),1,true));
  CHECK(h.receive(event(1,6),2,true)); CHECK(h.kind()==1 && h.motorOn());
  CHECK(snapshot(j,1)[2]==2);
  CHECK(h.receive(event(2,7),3,true)); CHECK(h.kind()==2);
  CHECK(snapshot(j,2)[2]==2);
  CHECK(h.receive(event(1,1,10),4,true)); CHECK(!h.receive(event(2,7,9),5,true));
  h.tick(5003); CHECK(h.kind()==1 && h.active()); h.tick(10003); CHECK(!h.active());
  CHECK(snapshot(j)[14]==4);
  // Bounded queue logs dropped and expired events without replaying them later.
  EventJournal qj; HouseholdAlerts q(qj); CHECK(q.receive(event(2),0,true));
  for(unsigned i=2;i<=7;++i) CHECK(q.receive(event(3,i),i,true));
  CHECK(snapshot(qj)[14]==2);
  q.tick(20000); CHECK(!q.active()); CHECK(snapshot(qj)[14]==7);
  CHECK(snapshot(qj,1)[2]==0);
  // Missing hardware records reception without claiming a motor request.
  EventJournal mj; HouseholdAlerts m(mj); CHECK(m.receive(event(1),0,false));
  CHECK(!m.active() && snapshot(mj,1)[2]==0);
  // Extended uptime crosses millis rollover without extending a pattern.
  ExtendedMillis clock; EventJournal wj; HouseholdAlerts w(wj);
  auto start=clock.update(0xfffffff0); CHECK(w.receive(event(1),start,true));
  w.tick(clock.update(0x20)); CHECK(w.active());
  w.tick(clock.update(0x1378)); CHECK(!w.active());
  EventJournal mutedJournal;HouseholdAlerts muted(mutedJournal);
  CHECK(muted.receive(event(2,1),0,true));CHECK(muted.receive(event(1,2),1,true));CHECK(muted.receive(event(3,3),2,true));
  muted.setAllowedSources(0);CHECK(!muted.active() && !muted.motorOn());CHECK(snapshot(mutedJournal)[14]==3);
  CHECK(snapshot(mutedJournal,1)[2]==2 && snapshot(mutedJournal,2)[2]==0 && snapshot(mutedJournal,3)[2]==0);
  CHECK(muted.receive(event(2,4),3,true));CHECK(!muted.active());CHECK(snapshot(mutedJournal,4)[2]==0);
  muted.setAllowedSources(7);muted.tick(4);CHECK(!muted.active());CHECK(!muted.receive(event(2,4),4,true));
  CHECK(muted.receive(event(1,5),5,true));muted.setAllowedSources(1);CHECK(muted.kind()==1);
  CHECK(muted.receive(event(2,6),6,true));CHECK(muted.kind()==1); // Muted fire cannot preempt.
  CHECK(muted.receive(event(3,7),7,true));CHECK(muted.kind()==1); // Sound is bit 1, fire is bit 2.
  muted.tick(5005);CHECK(!muted.active());muted.setAllowedSources(2);CHECK(muted.receive(event(3,8),5006,true));CHECK(muted.kind()==3);
  muted.setAllowedSources(4);CHECK(!muted.active());CHECK(muted.receive(event(2,9),5007,true));CHECK(muted.kind()==2);
  std::puts("PASS: household packet validation, rhythms, deduplication, priority, queue bounds, expiry and rollover");
}
