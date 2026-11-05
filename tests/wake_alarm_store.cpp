#include "../firmware/SmartifyBracelet/WakeAlarmStore.h"
#include <cassert>
#include <cstdio>
bool flashFails=false;
using namespace smartify;
int main() {
  WakeAlarmStore store;auto empty=store.load();assert(empty.valid()&&!empty.utc&&empty.revision==0);
  auto first=empty;first.utc=1793822500;first.revision=1;first.seal();assert(store.save(first));
  auto second=first;second.utc+=100;second.revision=2;second.seal();assert(store.save(second));
  WakeAlarmStore restart;assert(restart.load().utc==second.utc);
  // A torn newest slot leaves the previous committed schedule readable.
  _datawakeAlarmA[0]^=1;
  WakeAlarmStore recovered;assert(recovered.load().utc==first.utc);
  flashFails=true;assert(!recovered.save(second));
  WakeAlarmStore afterFailure;assert(afterFailure.load().utc==first.utc);
  flashFails=false;assert(recovered.save(second));
  auto canceled=second;canceled.utc=0;canceled.revision=3;canceled.seal();assert(recovered.save(canceled));
  WakeAlarmStore final;assert(final.load().utc==0&&final.load().revision==3);
  std::puts("PASS: alarm flash slot recovery, failed write readback, cancellation and restart");
}
