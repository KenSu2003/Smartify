#include "../EventJournal.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
using namespace smartify;
static std::array<uint8_t,20> control(uint8_t op,uint32_t seq=0) {
  std::array<uint8_t,20> p{}; p[0]=1; p[1]=op; p[2]=7; p[6]=9;
  for (unsigned i=0;i<4;++i) p[14+i]=uint8_t(seq>>(i*8));
  return p;
}
int main() {
  ExtendedMillis clock; CHECK(clock.update(0xfffffff0u)==0xfffffff0ULL);
  CHECK(clock.update(10)==0x10000000aULL);
  EventJournal journal; auto begin=control(1);
  auto revision=journal.revisionBytes(9); CHECK(revision[0]==1 && revision[4]==9 && revision[12]==0);
  CHECK(journal.control(begin.data(),20,9,10000));
  auto status=journal.snapshotBytes(); CHECK(status[0]==1 && status[1]==0 && status[14]==0 && status[16]==0);
  CHECK(!journal.record(0,1,1,1,0,0)); CHECK(!journal.record(1,0,1,1,0,0));
  CHECK(!journal.record(1,1,0,1,0,0)); CHECK(!journal.record(1,1,1,4,0,0));
  CHECK(!journal.record(1,1,1,1,3,0));
  CHECK(journal.record(0x1234,1,1,1,1,1000));
  CHECK(!journal.record(0x1234,1,1,1,1,2000));
  CHECK(journal.revisionBytes(9)[12]==1);
  CHECK(journal.record(0x1234,2,1,1,0,2000));
  journal.setReceiver(ReceiverState::ready);
  CHECK(journal.control(begin.data(),20,9,10000));
  status=journal.snapshotBytes(); CHECK(status[1]==2 && status[14]==2 && status[16]==2);
  auto select=control(2,1); CHECK(journal.control(select.data(),20,9,11000));
  auto event=journal.eventBytes(); CHECK(event[0]==1 && event[1]==1 && event[2]==1 && event[4]==1);
  CHECK(event[8]==0x34 && event[9]==0x12 && event[12]==9 && event[16]==1);
  for (uint32_t n=2;n<=40;++n) CHECK(journal.record(0x1234,2,n,1,0,11000+n));
  journal.setReceiver(ReceiverState::offline);
  CHECK(journal.control(select.data(),20,9,90000)); CHECK(journal.eventBytes()==event);
  CHECK(journal.snapshotBytes()==status);
  CHECK(journal.revisionBytes(9)[12]==41 && journal.revisionBytes(9)[1]==3);
  CHECK(journal.control(begin.data(),20,9,100000));
  status=journal.snapshotBytes(); CHECK(status[1]==3 && status[14]==32 && status[15]==1 && status[16]==41);
  CHECK(!journal.control(select.data(),20,9,100000)); CHECK(journal.eventBytes()[0]==0 && journal.snapshotBytes()[0]==0);
  CHECK(journal.control(begin.data(),20,9,100000));
  auto bad=control(2,10); bad[6]=8; CHECK(!journal.control(bad.data(),20,9,100000));
  CHECK(!journal.control(begin.data(),19,9,100000));
  uint8_t longPacket[21]={}; std::memcpy(longPacket,begin.data(),20); CHECK(!journal.control(longPacket,21,9,100000));
  CHECK(journal.control(begin.data(),20,9,100000)); journal.clearSnapshot();
  select=control(2,10); CHECK(!journal.control(select.data(),20,9,100000));
  CHECK(journal.control(begin.data(),20,9,100000)); CHECK(journal.snapshotBytes()[14]==32);
  std::puts("PASS: event validation, deduplication, frozen snapshot, overflow, selection identity, disconnect reset and millis wrap");
}
