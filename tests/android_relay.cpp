#include "../firmware/SmartifyBracelet/AndroidRelay.h"
#include <cstdio>
#include <cstdlib>
bool flashFails=false;
#define CHECK(x) do {if(!(x)){std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x);std::exit(1);}}while(0)
static std::array<uint8_t,20> packet(uint8_t op,uint32_t id){
 std::array<uint8_t,20> p{};p[0]=1;p[1]=op;
 for(uint8_t i=0;i<4;++i)p[2+i]=uint8_t(id>>(8*i));return p;
}
int main(){
 smartify::PhoneBondStore bond;bond.load();bond.allowPairing(true);
 uint8_t address[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2};
 CHECK(bond.storeIRK(address,irk) && bond.storeLTK(address,ltk));bond.flush(false);
 smartify::AndroidRelay relay(bond);relay.connected();
 auto send=[&](const std::array<uint8_t,20>& p){relay.control(p.data(),20,0,true,true,true);return relay.result()[6];};
 CHECK(send(packet(1,1))==5);
 for(uint32_t id=2;id<20;++id)CHECK(send(packet(2,id))==2);
 CHECK(send(packet(1,1))==5);bond.flush(false);CHECK(relay.persisted());
 CHECK(send(packet(1,1))==0 && relay.enabled());
 CHECK(send(packet(2,2))==1); // The old BUSY request was evicted, never re-executed.
 // Every reserved byte is checked, including bytes after the event UID.
 uint32_t id=20;
 for(uint8_t op=1;op<=4;++op){
  for(uint8_t reserved=op<=2?6:11;reserved<20;++reserved){
   auto p=packet(op,id++);if(op>2){p[6]=1;p[7]=1;}p[reserved]=1;CHECK(send(p)==1);
  }
 }
 auto event=packet(3,id++);event[6]=2;event[7]=55;
 for(size_t n=0;n<20;++n){relay.control(event.data(),n,0,true,true,true);CHECK(relay.result()[6]==1);}
 relay.control(nullptr,0,0,true,true,true);CHECK(relay.result()[6]==1);
 CHECK(!relay.notifications.active() && relay.notifications.accepted()==0);
 CHECK(send(event)==0 && relay.notifications.active());
 const auto original=relay.result();
 auto call=packet(3,id++);call[6]=1;call[7]=56;CHECK(send(call)==0);
 CHECK(relay.notifications.activeUID()==56 && relay.notifications.accepted()==2);
 CHECK(send(event)==0 && relay.result()==original && relay.notifications.activeUID()==56);
 auto changed=event;changed[7]=57;CHECK(send(changed)==1 && relay.notifications.accepted()==2);
 auto removal=packet(4,UINT32_MAX);removal[6]=1;removal[7]=56;CHECK(send(removal)==0 && !relay.notifications.active());
 auto lower=packet(3,id++);lower[6]=1;lower[7]=58;CHECK(send(lower)==1 && !relay.notifications.active());
 CHECK(send(packet(1,0))==1);relay.disconnected();relay.connected();CHECK(send(packet(1,1))==5);
 CHECK(relay.persisted());event=packet(3,2);event[6]=1;event[7]=56;CHECK(send(event)==0);
 CHECK(relay.notifications.accepted()==1 && relay.notifications.suppressed()==0);
 std::puts("PASS: Android Pending survives cache churn, exact reserved/length validation, original result replay and request exhaustion reset");
}
