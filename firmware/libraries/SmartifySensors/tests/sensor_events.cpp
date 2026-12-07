#include <SensorEvents.h>
#include <cstdio>
#include <cstdlib>
using namespace smartify;
#define CHECK(x) do { if(!(x)) { std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
int main() {
  SensorEvents door(42,9); CHECK(door.packet().kind==0);
  door.press(0xfffffff0); CHECK(door.packet().id==1 && door.packet().kind==1);
  door.press(0x20); CHECK(door.packet().id==2); door.tick(0x13a8); CHECK(door.packet().kind==0);
  SensorEvents mic(43,10);
  mic.sample(false,true,0); CHECK(mic.packet().kind==3 && mic.packet().id==1);
  mic.sample(false,true,4000); CHECK(mic.packet().id==1);
  mic.sample(true,true,4001); CHECK(mic.packet().kind==2 && mic.packet().id==2);
  mic.sample(true,true,9000); CHECK(mic.packet().id==2);
  mic.sample(false,false,13999); CHECK(mic.packet().kind==2);
  mic.sample(false,false,14000); CHECK(mic.packet().kind==0);
  mic.sample(true,true,14001); CHECK(mic.packet().id==3 && mic.packet().kind==2);
  SensorEvents silent(0,0); silent.press(0); CHECK(!silent.packet().valid());
  std::puts("PASS: source press IDs, sustained episode deduplication, fire priority, rearming and rollover");
}
