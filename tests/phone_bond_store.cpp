#include "../firmware/SmartifyBracelet/PhoneBondStore.h"
#include <cassert>
#include <cstdio>
bool flashFails=false;
int main(){
 using namespace smartify;
 PhoneBondStore b; b.load(); assert(!b.bonded());
 uint8_t a[6]={1,2,3,4,5,6},irk[16]={1},ltk[16]={2},out[16]={};
 assert(!b.storeIRK(a,irk)); b.allowPairing(true);
 assert(b.storeIRK(a,irk)); assert(b.storeLTK(a,ltk));
 assert(b.authenticated()); assert(!b.bonded());
 b.flush(true); assert(!b.bonded()); b.flush(false); assert(b.bonded());
 assert(!b.enabled()); b.setEnabled(true); b.flush(false); assert(b.enabled());
 PhoneBondStore restored; restored.load(); assert(restored.enabled());
 assert(restored.getLTK(a,out)); assert(!memcmp(ltk,out,16));
 a[0]=9; assert(!restored.getLTK(a,out));
 flashFails=true; restored.setEnabled(false); restored.flush(false); assert(restored.failed());
 flashFails=false; assert(restored.forget());
 PhoneBondStore cleared; cleared.load(); assert(!cleared.bonded() && !cleared.enabled());
 std::puts("PASS: bond persistence, motor deferral, owner authentication, save failure and forget");
}
