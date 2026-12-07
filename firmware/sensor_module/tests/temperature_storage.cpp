#include "../TemperatureStorage.h"
#include <cassert>
#include <cstdio>
using namespace smartify::temperature;
struct Flash {
  TemperatureRecord slots[2]{}; bool corrupt=false;int last=-1;
  TemperatureRecord read(unsigned i) { return slots[i]; }
  void write(unsigned i,const TemperatureRecord& r) { last=int(i);slots[i]=r;if(corrupt)slots[i].bytes[10]^=255; }
};
int main() {
  Flash flash;TemperatureStorage<Flash> store(flash);Configuration c;
  assert(!store.load(c));c.thresholdTenths=450;c.revision=1;c.persisted=true;
  assert(store.save(c));int first=flash.last;
  Configuration read;TemperatureStorage<Flash> restarted(flash);assert(restarted.load(read));assert(read.thresholdTenths==450 && read.revision==1 && read.persisted);
  c.thresholdTenths=600;c.revision=2;flash.corrupt=true;assert(!restarted.save(c));assert(flash.last!=first);
  TemperatureStorage<Flash> afterFailure(flash);assert(afterFailure.load(read));assert(read.revision==1 && read.thresholdTenths==450);
  flash.corrupt=false;assert(afterFailure.save(c));TemperatureStorage<Flash> afterSave(flash);assert(afterSave.load(read));assert(read.revision==2 && read.thresholdTenths==600);
  flash.slots[flash.last].bytes[0]^=1;TemperatureStorage<Flash> afterCorruption(flash);assert(afterCorruption.load(read));assert(read.revision==1);
  c.thresholdTenths=3801;c.revision=3;assert(!afterCorruption.save(c));
  c.thresholdTenths=3800;assert(afterCorruption.save(c));
  TemperatureStorage<Flash> upper(flash);assert(upper.load(read) && read.thresholdTenths==3800);
  std::puts("temperature storage: alternating slots, restart, corrupt/failed-write fallback passed");
}
