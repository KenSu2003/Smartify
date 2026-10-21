#include "../firmware/SmartifyBracelet/PhoneLink.h"
#include <cassert>
int main(){
 smartify::PhoneLink p(true,true); assert(p.enterSetup(0)); assert(p.connect(0));
 p.enterPhone(); p.tick(60001); assert(p.connected());
 unsigned char b[20]={1,4,1,0,0,0,0,0,0,0,2};
 assert(p.command(b,20,60001).bytes[6]==0); p.cancelPreview(); assert(!p.motorOn());
 p.setExternalMotorBusy(true); b[2]=2; assert(p.command(b,20,60002).bytes[6]==3);
 p.setPriorityAlert(true); assert(p.connected()); p.setPriorityAlert(false);
 p.leavePhone(60002); p.tick(90002); assert(!p.connected());
}
