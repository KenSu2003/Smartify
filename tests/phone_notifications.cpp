#include "../firmware/SmartifyBracelet/PhoneNotifications.h"
#include "../firmware/SmartifyBracelet/PhoneBond.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#define CHECK(x) do { if(!(x)){std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x);std::exit(1);} } while(0)
using smartify::PhoneNotifications;
static void send(PhoneNotifications& n,uint32_t uid,uint8_t category,uint32_t now,uint8_t event=0,uint8_t flags=0) {
  uint8_t b[]={event,flags,category,1,uint8_t(uid),uint8_t(uid>>8),uint8_t(uid>>16),uint8_t(uid>>24)};
  n.receive(b,8,now);
}
int main() {
  PhoneNotifications cancellation; cancellation.beginSession(); cancellation.setEnabled(true); send(cancellation,99,1,0); CHECK(cancellation.activeCall()); cancellation.cancel(); CHECK(!cancellation.active());
  PhoneNotifications n; send(n,1,1,0); CHECK(!n.active());
  n.beginSession(); n.setEnabled(true);
  send(n,1,6,0); CHECK(n.active() && n.motorOn() && n.accepted()==1);
  n.tick(300); CHECK(!n.motorOn()); n.tick(600); CHECK(n.motorOn());
  send(n,1,6,601); CHECK(n.accepted()==1);
  send(n,2,1,700); CHECK(n.activeUID()==2 && n.accepted()==2);
  n.tick(850); CHECK(!n.motorOn()); n.tick(1000); CHECK(n.motorOn());
  send(n,3,4,1010); CHECK(n.activeUID()==2);
  send(n,2,1,1020,2); CHECK(!n.active());
  send(n,2,1,1030); CHECK(!n.active());
  send(n,4,1,1040,1); CHECK(!n.active());
  send(n,5,1,1050,0,4); send(n,6,1,1060,0,1); CHECK(!n.active());
  send(n,7,6,1070); CHECK(!n.active()); // Ordinary burst is coalesced.
  send(n,8,6,6000); CHECK(n.active()); n.tick(7200); CHECK(!n.active());
  send(n,9,1,7300); n.setPriorityAlert(true); CHECK(!n.active());
  send(n,10,1,7400); n.setPriorityAlert(false); send(n,10,1,7500); CHECK(!n.active());
  send(n,11,1,7600); n.setEnabled(false); CHECK(!n.active());
  n.setEnabled(true); send(n,11,1,7700); CHECK(!n.active());
  uint8_t bad[9]={}; n.receive(bad,7,7800); n.receive(bad,9,7800); CHECK(!n.active());
  n.endSession(); send(n,12,1,7900); CHECK(!n.active());
  n.beginSession(); n.setEnabled(true); send(n,1,1,0xfffffff0u);
  n.tick(0x00001378u); CHECK(!n.active()); // 5000 ms across wrap.
  n.endSession(); n.beginSession();
  for(uint32_t id=0;id<128;++id) send(n,id,6,id,0,4);
  send(n,129,1,10000); CHECK(n.active() && n.accepted()==1);
  send(n,129,1,10001); CHECK(n.accepted()==1);
  n.tick(15000); send(n,130,1,16000); CHECK(n.accepted()==2);
  n.endSession(); n.beginSession();
  for(uint32_t id=0;id<512;++id) send(n,id,6,id,0,4);
  send(n,1000,1,20000); CHECK(n.active() && n.accepted()==1);
  PhoneNotifications invalid; invalid.beginSession(); invalid.setEnabled(true);
  uint8_t reservedFlags[8]={0,0x20,1,1,255,0,0,0};
  invalid.receive(reservedFlags,8,0); CHECK(!invalid.active());
  smartify::PhoneBond bond; CHECK(!bond.valid());
  uint8_t address[6]={1,2,3,4,5,6}, irk[16]={1}, ltk[16]={2};
  bond.set(address,irk,ltk,true,1); CHECK(bond.valid() && bond.enabled==1);
  auto corrupt=bond; corrupt.ltk[3]^=1; CHECK(!corrupt.valid());
  corrupt=bond; corrupt.enabled=2; corrupt.seal(); CHECK(!corrupt.valid());
  std::puts("PASS: ANCS parsing, priority, coalescing, session dedup, capacity, timing and bond integrity");
}
