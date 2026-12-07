#include "../HouseholdAlerts.h"
#include "../PhoneLink.h"
#include "../PhoneNotifications.h"
#include "../WakeAlarm.h"
#include "HapticExpectations.h"
#include <cassert>
#include <cstdio>
using namespace smartify;
struct Storage {
  WakeAlarmRecord saved{};
  WakeAlarmRecord load() const{return saved;}
  bool save(const WakeAlarmRecord& r){saved=r;return true;}
};
static std::array<uint8_t,20> command(uint8_t op,uint32_t id,uint32_t value) {
  std::array<uint8_t,20> b{};b[0]=1;b[1]=op;
  for(unsigned i=0;i<4;++i){b[2+i]=uint8_t(id>>(8*i));b[10+i]=uint8_t(value>>(8*i));}
  return b;
}
int main() {
  for(uint8_t kind=1;kind<=3;++kind) {
    EventJournal journal;HouseholdAlerts alert(journal);
    const unsigned scenario=kind==1?2:kind==2?3:1;
    assert(alert.receive(SensorPacket{kind,42,9,1},0,true));
    for(uint32_t t=0;t<=5000;++t){alert.tick(t);assert(alert.motorOn()==expectedOn(scenario,t));assert(alert.active()==(t<5000));}
  }
  for(uint8_t pattern=1;pattern<=3;++pattern) {
    PhoneLink preview(true);assert(preview.enterSetup(0));assert(preview.connect(0));
    auto b=command(4,1,pattern);assert(preview.command(b.data(),20,0).bytes[6]==0);
    for(uint32_t t=0;t<=5000;++t){preview.tick(t);assert(preview.motorOn()==expectedOn(pattern,t));}
    b=command(7,2,pattern);assert(preview.command(b.data(),20,6000).bytes[6]==0);
    for(uint32_t t=0;t<=5000;++t){preview.tick(t+6000);assert(preview.motorOn()==expectedOn(6,t));}
  }
  for(uint8_t category:{uint8_t(1),uint8_t(6)}) {
    PhoneNotifications n;n.beginSession();n.setEnabled(true);
    uint8_t b[]={0,0,category,1,1,0,0,0};assert(n.receive(b,8,0xfffffff0));
    for(uint32_t t=0;t<=5000;++t){n.tick(0xfffffff0u+t);assert(n.motorOn()==expectedOn(category==1?4:5,t));}
  }
  Storage store;WakeAlarm<Storage> wake(store);wake.connect();
  auto sync=command(1,1,1793822400u);assert(wake.control(sync.data(),20,0,false));
  auto set=command(2,2,1793822401u);assert(wake.control(set.data(),20,0,false));
  for(uint32_t t=0;t<=5000;++t){wake.tick(t+1000,false,true,true);assert(wake.motorOn()==expectedOn(6,t));}
  EventJournal j;HouseholdAlerts h(j);assert(h.receive(SensorPacket{1,42,9,1},0,true));
  h.tick(300);assert(h.active()&&!h.motorOn());
  assert(h.receive(SensorPacket{2,42,9,2},300,true));assert(h.kind()==2&&h.motorOn());
  const auto trigger=h.motorTrigger();h.tick(1701);assert(h.motorOn()&&h.motorTrigger()==trigger+1);
  h.tick(1701);assert(h.motorTrigger()==trigger+1);
  h.tick(5300);assert(!h.motorOn()&&!h.active());
  std::puts("PASS: six distinct scenario traces, matching previews, rollover, finite playback and fire preemption during silence");
}
