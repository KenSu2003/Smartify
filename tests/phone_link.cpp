#include "../firmware/SmartifyBracelet/PhoneLink.h"
#include <array>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #x); std::exit(1); } } while (0)
using namespace smartify;
using Packet = std::array<uint8_t, 20>;
static Packet preview(uint32_t id = 42, uint8_t pattern = 2) {
  Packet p = {1,4,42,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0};
  for (int i=0;i<4;++i) p[2+i] = uint8_t(id >> (8*i));
  p[10]=pattern;
  return p;
}
static void ready(PhoneLink& link, uint32_t now=0) {
  CHECK(link.enterSetup(now));
  CHECK(link.connect(now));
}
static Reply send(PhoneLink& link, const Packet& p, uint32_t now=0) { return link.command(p.data(),p.size(),now); }

// A missing start/stop transition or delay-based replay breaks these boundaries.
static void finite_preview() {
  const uint32_t periods[]={600,300,150};
  for (uint8_t pattern=1;pattern<=3;++pattern) {
    PhoneLink l(true); ready(l);
    auto r=send(l,preview(42,pattern)); CHECK(r.available); CHECK(r.bytes[6]==0);
    for (uint32_t now=0;now<5000;++now) {
      l.tick(now); CHECK(l.previewActive());
      CHECK(l.motorOn()==(now%periods[pattern-1]<periods[pattern-1]/2));
    }
    l.tick(5000); CHECK(!l.motorOn()); CHECK(!l.previewActive());
    CHECK(send(l,preview(43,pattern),5001).bytes[6]==0);
    l.tick(20000); CHECK(!l.motorOn()); CHECK(!l.previewActive());
  }
}
// Duplicate resolution must precede BUSY, never restart the motor or extend its phase.
static void duplicate_and_busy() {
  PhoneLink l(true); ready(l); auto first=send(l,preview());
  CHECK(send(l,preview(),100).bytes==first.bytes);
  CHECK(send(l,preview(43),100).bytes[6]==3);
  auto changed=preview(); changed[10]=3;
  CHECK(send(l,changed,110).bytes[6]==1);
  l.tick(5000); CHECK(!l.motorOn());
  CHECK(send(l,preview(43),5001).bytes[6]==3); // A cached failure cannot become an actuation.
  CHECK(!l.motorOn());
  CHECK(send(l,preview(44),5001).bytes[6]==0);
}
// Reject packets before side effects; malformed writes cannot stretch setup.
static void invalid_packets() {
  const int offsets[]={0,10,14,18,19};
  for (int offset: offsets) {
    PhoneLink l(true); ready(l); auto p=preview(); p[offset]=99;
    auto r=send(l,p); CHECK(r.available); CHECK(r.bytes[6]==1); CHECK(!l.motorOn());
    l.tick(30000); CHECK(l.mode()==Mode::recovering);
  }
  for (uint8_t pattern: {0,4}) {
    PhoneLink l(true); ready(l);
    CHECK(send(l,preview(42,pattern)).bytes[6]==1); CHECK(!l.motorOn());
  }
  for (size_t size: {size_t(0),size_t(6),size_t(19),size_t(21)}) {
    PhoneLink l(true); ready(l); uint8_t b[21]={};
    auto valid=preview(); std::memcpy(b,valid.data(),20);
    l.command(b,size,0); CHECK(!l.motorOn());
  }
  PhoneLink l(true); ready(l); auto zero=preview(0);
  CHECK(!send(l,zero).available); CHECK(!l.motorOn());
  auto unsupported=preview(); unsupported[1]=2;
  CHECK(send(l,unsupported).bytes[6]==6); CHECK(!l.motorOn());
  PhoneLink absent(false); ready(absent);
  CHECK(send(absent,preview()).bytes[6]==6); CHECK(!absent.motorOn());
}
// A previous result evicted from the eight-slot cache must not be replayable.
static void cache_and_sessions() {
  PhoneLink l(true); ready(l);
  for (uint32_t id=1;id<=10;++id) CHECK(send(l,preview(id),id*5001).bytes[6]==0);
  l.tick(55010); CHECK(!l.motorOn());
  CHECK(send(l,preview(1),55010).bytes[6]==1); CHECK(!l.motorOn());
  CHECK(send(l,preview(10),55011).bytes[6]==0); CHECK(!l.motorOn());
  l.disconnect(); CHECK(l.mode()==Mode::recovering);
  ready(l,56000); CHECK(send(l,preview(1),56000).bytes[6]==0);
}
// Inactivity, absolute deadline, wraparound, and interruption stop the output.
static void deadlines_and_interruptions() {
  PhoneLink l(true); ready(l); l.tick(29999); CHECK(l.mode()==Mode::setup);
  l.tick(30000); CHECK(l.mode()==Mode::recovering); CHECK(!l.connected());
  CHECK(!send(l,preview(),30000).available);
  PhoneLink total(true); ready(total);
  CHECK(send(total,preview(1),29000).bytes[6]==0);
  CHECK(send(total,preview(2),58000).bytes[6]==0);
  total.tick(59999); CHECK(total.mode()==Mode::setup);
  total.tick(60000); CHECK(total.mode()==Mode::recovering);
  PhoneLink duplicate(true); ready(duplicate);
  CHECK(!duplicate.enterSetup(25000)); // Re-entry cannot reset the absolute deadline.
  duplicate.tick(30000); CHECK(duplicate.mode()==Mode::recovering);
  PhoneLink wrap(true); const uint32_t start=0xffffff00u; ready(wrap,start);
  CHECK(send(wrap,preview(),start).bytes[6]==0);
  wrap.tick(start+300u); CHECK(wrap.motorOn());
  wrap.tick(start+450u); CHECK(!wrap.motorOn());
  wrap.tick(start+5000u); CHECK(!wrap.motorOn()); CHECK(!wrap.previewActive());
  wrap.tick(start+30000u); CHECK(wrap.mode()==Mode::recovering);
  PhoneLink disconnected(true); ready(disconnected); send(disconnected,preview());
  disconnected.disconnect(); CHECK(!disconnected.motorOn()); CHECK(!disconnected.previewActive());
  CHECK(!send(disconnected,preview(43),1).available);
  PhoneLink alert(true); ready(alert); send(alert,preview());
  alert.setPriorityAlert(true); CHECK(!alert.motorOn()); CHECK(alert.mode()==Mode::setup); CHECK(alert.connected());
  CHECK(!alert.enterSetup(1)); alert.setPriorityAlert(false); CHECK(!alert.enterSetup(2));
  alert.disconnect(); CHECK(alert.enterSetup(3));
}
static void device_info() {
  uint8_t b[20]; PhoneLink l(true);
  l.deviceInfo(0x12345678,0x0807060504030201ull,b);
  CHECK(b[17]==3); ready(l);
  l.deviceInfo(0x12345678,0x0807060504030201ull,b);
  const uint8_t golden[]={1,3,0x78,0x56,0x34,0x12,1,2,3,4,5,6,7,8,2,0,2,2,0,0};
  CHECK(std::memcmp(b,golden,20)==0);
  PhoneLink absent(false); absent.deviceInfo(1,1,b); CHECK(b[14]==0);
}
static void alarm_source() {
  PhoneLink link(true);ready(link);auto alarm=preview(1);alarm[1]=7;
  CHECK(send(link,alarm).bytes[6]==0 && link.alarmActive());
  link.setAlarmAllowed(false);CHECK(!link.alarmActive() && !link.motorOn());
  alarm=preview(2);alarm[1]=7;CHECK(send(link,alarm,1).bytes[6]==6 && !link.previewActive());
  CHECK(send(link,preview(3),2).bytes[6]==0 && !link.alarmActive());link.setAlarmAllowed(false);CHECK(link.previewActive());
  link.cancelPreview();link.setAlarmAllowed(true);CHECK(!link.previewActive());
  CHECK(send(link,alarm,3).bytes[6]==6 && !link.previewActive()); // Muted cached requests never replay.
  alarm=preview(4);alarm[1]=7;CHECK(send(link,alarm,4).bytes[6]==0 && link.alarmActive());
  link.tick(5004);CHECK(!link.alarmActive());
  alarm=preview(5);alarm[1]=7;alarm[14]=1;CHECK(send(link,alarm,5005).bytes[6]==1 && !link.previewActive());
}
int main() {
  alarm_source();
  finite_preview(); duplicate_and_busy(); invalid_packets(); cache_and_sessions();
  deadlines_and_interruptions(); device_info();
  std::puts("PASS: 6 firmware behavior groups (packet, timing, replay, session, identity, interruption)");
}
