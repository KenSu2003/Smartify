#include "../Smartify_Doorbell_Bench/ButtonLogic.h"
#include <assert.h>
#include <stdio.h>

int main() {
  ButtonLogic b;
  b.begin(true, 0);
  assert(!b.update(true, 30));
  assert(!b.update(false, 100));
  assert(!b.update(true, 105));
  assert(!b.update(false, 110));
  assert(!b.update(false, 139));
  assert(b.update(false, 140)); // One event after contact bounce settles.
  for (uint32_t t = 141; t < 10140; ++t) assert(!b.update(false, t));
  assert(b.isPressed());
  assert(!b.update(true, 10140));
  assert(!b.update(false, 10150)); // Brief release cannot rearm.
  assert(!b.update(false, 10180));
  assert(!b.update(true, 10200));
  assert(!b.update(true, 10230));
  assert(!b.isPressed());
  assert(!b.update(false, 10300));
  assert(b.update(false, 10330));

  ButtonLogic held;
  held.begin(false, 0);
  assert(!held.update(false, 30));
  assert(!held.update(false, 10000)); // Booting with button held is silent.
  assert(!held.update(true, 10001));
  assert(!held.update(true, 10031));
  assert(!held.update(false, 10100));
  assert(held.update(false, 10130));

  ButtonLogic noise;
  noise.begin(true, 0);
  assert(!noise.update(true, 30));
  assert(!noise.update(false, 100));
  assert(!noise.update(true, 129)); // A <30 ms pulse is rejected.
  assert(!noise.update(true, 159));
  assert(!noise.isPressed());

  ButtonLogic wrap;
  wrap.begin(true, 0xffffffa0u);
  assert(!wrap.update(true, 0xffffffbeu));
  assert(!wrap.update(false, 0xfffffff0u));
  assert(!wrap.update(false, 0xdu));
  assert(wrap.update(false, 0xeu)); // Debounce works through millis overflow.
  puts("PASS: contact bounce, held press, short release, rearm, startup-held, short pulse, timer rollover");
}
