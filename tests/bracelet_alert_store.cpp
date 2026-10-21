#include "../firmware/SmartifyBracelet/BraceletAlertStore.h"
#include <cassert>
#include <cstdio>
bool flashFails=false;
using namespace smartify;
int main(){
 BraceletAlertSettings settings;BraceletAlertStore store(settings);store.load(123);assert(settings.callsAllowed());
 uint8_t b[20]={1,4,1};settings.control(b,20,0,true);assert(settings.persistencePending());store.flush(true);assert(settings.persistencePending());store.flush(false);assert(!settings.callsAllowed());
 BraceletAlertSettings reboot;BraceletAlertStore again(reboot);again.load(123);assert(!reboot.callsAllowed());
 b[2]=2;b[6]=1;settings.control(b,20,0,true);flashFails=true;store.flush(false);assert(!settings.callsAllowed());flashFails=false;
 again.load(123);assert(!reboot.callsAllowed());again.load(456);assert(reboot.callsAllowed());

 b[2]=3;b[6]=0;settings.control(b,20,0,true);store.load(456);store.flush(false);assert(settings.callsAllowed());

 store.load(123);b[2]=4;b[6]=1;settings.control(b,20,0,true);store.flush(false);assert(settings.callsAllowed());
 _dataalertPolicyA[sizeof(AlertPolicyRecord)-4]^=0xff;
 again.load(123);assert(!reboot.callsAllowed());

 store.load(456);uint8_t mask[20]={1,8,1,0,0,0,5};settings.control(mask,20,0,true);store.flush(false);assert(settings.sourcesAllowed()==5);again.load(456);assert(reboot.sourcesAllowed()==5);
 mask[2]=2;mask[6]=0;settings.control(mask,20,0,true);flashFails=true;store.flush(false);flashFails=false;assert(settings.sourcesAllowed()==5);again.load(456);assert(reboot.sourcesAllowed()==5);again.load(999);assert(reboot.sourcesAllowed()==15);
 assert(settings.record().magic==0x53415032);auto& legacy=const_cast<AlertPolicyRecord&>(settings.record());legacy.magic=0x53415031;legacy.checksum=legacy.digest();assert(!legacy.valid(456));
 std::puts("PASS: two-slot bound policy persistence, motor deferral, failed flash and reboot");
}
