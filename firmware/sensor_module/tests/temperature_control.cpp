#include "../TemperatureControl.h"
#include <cassert>
#include <cstdio>
using namespace smartify::temperature;
static void put(Packet& p,int offset,uint32_t v,int bytes=4) { for(int i=0;i<bytes;++i) p[offset+i]=uint8_t(v>>(8*i)); }
static uint32_t get(const Packet& p,int offset,int bytes=4) { uint32_t v=0; for(int i=0;i<bytes;++i) v|=uint32_t(p[offset+i])<<(8*i); return v; }
struct Memory {
  Configuration value; bool exists=false,fail=false; int writes=0;
  bool load(Configuration& c) { if(exists)c=value; return exists; }
  bool save(const Configuration& c) { ++writes; if(fail)return false; value=c;exists=true;return true; }
};
static Packet command(uint32_t id,uint32_t rev,int threshold=450,bool enabled=true) {
  Packet p{};p[0]=1;p[1]=1;put(p,2,id);put(p,6,rev);put(p,10,threshold,2);p[12]=enabled;return p;
}
int main() {
  {
    Memory m;TemperatureControl<Memory> hot(m);
    hot.sample(6100,true,10);hot.sample(5900,true,20);
    auto same=command(1,0,600);hot.receive(same.data(),20,true);
    assert(hot.thermalActive(20)); // saving in the hysteresis band must preserve the latch
    hot.sample(6100,true,30);hot.sample(0,false,40);
    same=command(2,1,600);hot.receive(same.data(),20,true);
    assert(hot.thermalActive(40)); // saving during a fault must not clear observed heat
  }
  Memory memory; TemperatureControl<Memory> control(memory);
  auto initial=control.snapshot(); assert(initial[0]==1 && get(initial,10,2)==600 && initial[12]==1 && initial[13]==0);
  auto p=command(1,0);auto r=control.receive(p.data(),20,false);assert(r[1]==4 && memory.writes==0);
  for(size_t n: {size_t(0),size_t(19),size_t(21)}) assert(control.receive(p.data(),n,true)[1]==1);
  for(int at: {0,1,12,13,19}) { auto bad=p;bad[at]=255;assert(control.receive(bad.data(),20,true)[1]==1); }
  for(int threshold: {-1,3801,32767}) { auto bad=command(2,0,threshold);assert(control.receive(bad.data(),20,true)[1]==1); }
  auto zero=command(0,0);assert(control.receive(zero.data(),20,true)[1]==1);
  auto conflict=command(2,3);assert(control.receive(conflict.data(),20,true)[1]==3);
  control.disconnected(); // the storage test starts a new request session
  memory.fail=true;r=control.receive(p.data(),20,true);assert(r[1]==2 && get(control.snapshot(),10,2)==600 && control.snapshot()[13]==0);
  memory.fail=false;control.disconnected();r=control.receive(p.data(),20,true);
  assert(r[1]==0 && r[13]==1 && get(r,2)==1 && get(r,6)==1 && get(r,10,2)==450);
  int writes=memory.writes;assert(control.receive(p.data(),20,true)==r && memory.writes==writes);
  auto reused=command(1,1,600);assert(control.receive(reused.data(),20,true)[1]==1);
  auto second=command(2,1,600);assert(control.receive(second.data(),20,true)[1]==0);
  assert(control.receive(p.data(),20,true)[1]!=0); // an older ID cannot roll back after another request
  TemperatureControl<Memory> reloaded(memory); assert(get(reloaded.snapshot(),10,2)==600 && reloaded.snapshot()[13]==1);
  control.sample(5999,true,100);assert(!control.thermalActive(100));
  control.sample(6000,true,200);assert(control.thermalActive(200));
  control.sample(5801,true,300);assert(control.thermalActive(300));
  control.sample(5800,true,400);assert(!control.thermalActive(400));
  auto t=control.telemetry(3401,0);assert(!(t[1]&1) && (t[1]&4));
  control.sample(9000,false,4000);assert(control.telemetry(4000,0)[1]&4);
  control.sample(6100,true,4100);assert(control.thermalActive(4100));
  auto off=command(3,2,600,false);assert(control.receive(off.data(),20,true)[1]==0);assert(!control.thermalActive(4100));
  control.sample(6100,true,UINT32_MAX-100);assert(get(control.telemetry(50,0),10)==151);
  for (int threshold : {1489, 3711}) { // 300 and 700 degrees Fahrenheit
    Memory saved;
    TemperatureControl<Memory> device(saved);
    auto request = command(1, 0, threshold);
    auto result = device.receive(request.data(), request.size(), true);
    assert(result[1] == 0 && result[13] == 1);
    TemperatureControl<Memory> restarted(saved);
    assert(get(restarted.snapshot(), 10, 2) == unsigned(threshold));
    restarted.sample(threshold * 10 - 1, true, 100);
    assert(!restarted.thermalActive(100));
    restarted.sample(threshold * 10, true, 200);
    assert(restarted.thermalActive(200));
  }
  Memory upperMemory;TemperatureControl<Memory> upper(upperMemory);
  assert(readLE(capabilities(1).data()+8,2)==3800);
  auto maximum=command(1,0,3800);assert(upper.receive(maximum.data(),20,true)[1]==0);
  upper.sample(37999,true,100);assert(!upper.thermalActive(100));
  upper.sample(38000,true,600);assert(upper.thermalActive(600));
  std::puts("temperature control: validation, persistence, replay, hysteresis, freshness passed");
}
