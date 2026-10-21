#include "../firmware/SmartifyBracelet/SensorInbox.h"
#include <cstdio>
#include <cstdlib>
using namespace smartify;
#define CHECK(x) do { if(!(x)) { std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
int main() {
  SensorInbox inbox; SensorPacket p{};
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-002",0,9); CHECK(inbox.take(p) && p.kind==1 && p.id==1);
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-002",1,9); CHECK(!inbox.take(p));
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-000",2,9);
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-001",3,9); CHECK(inbox.take(p) && p.kind==2 && p.id==2);
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-003",4,9); CHECK(inbox.take(p) && p.kind==3);
  for(const char* name:{"SMARTIFY-00000000-002","SMARTIFY-0000002G-002","SMARTIFY-0000002A-004","SMARTIFY-0000002A-002x","SMARTIFY-0000002A-02"}) {
    inbox.offer(nullptr,0,name,5,9); CHECK(!inbox.take(p));
  }
  auto bytes=SensorPacket{1,42,10,8}.encode();
  inbox.offer(bytes.data(),24,"SMARTIFY-0000002A-002",6,9); CHECK(inbox.take(p) && p.boot==10 && p.id==8);
  bytes[4]=2; inbox.offer(bytes.data(),24,"SMARTIFY-0000002A-002",7,9); CHECK(!inbox.take(p));
  // An updated node must not also produce a synthesized legacy event.
  inbox.offer(nullptr,0,"SMARTIFY-0000002A-002",8,9); CHECK(!inbox.take(p));
  bytes[4]=1;
  for(unsigned i=0;i<100;++i) inbox.offer(bytes.data(),24,"",i,9);
  CHECK(inbox.take(p)); CHECK(!inbox.take(p));
  std::puts("PASS: sensor ingress validation, legacy edges, numbered preference and duplicate queue protection");
}
