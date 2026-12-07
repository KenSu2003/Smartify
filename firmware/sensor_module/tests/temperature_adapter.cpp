#include "../TemperatureSession.h"
#include <cassert>
#include <cstdio>
using smartify::temperature::TemperatureSession;
int main() {
 TemperatureSession retained;retained.connected(0,true);retained.observed(2);retained.disconnected();
 assert(retained.advertised(1,TemperatureSession::winner(false,false,true))==2);
 assert(retained.advertised(1,3)==3);
 assert(retained.advertised(5001,1)==1);
 TemperatureSession s;s.connected(100,true);assert(!s.expired(10099));assert(s.expired(10100));
 s.observed(2);s.observed(0);assert(s.disconnected()==2);assert(s.disconnected()==0);
 s.connected(200,false);assert(!s.expired(89000));assert(s.expired(90200));s.observed(1);s.observed(3);s.observed(2);assert(s.disconnected()==3);
 s.connected(UINT32_MAX-50,true);assert(s.expired(10000));
 for(int fire=0;fire<2;++fire)for(int hot=0;hot<2;++hot)for(int loud=0;loud<2;++loud)
  assert(TemperatureSession::winner(fire,hot,loud)==(fire?3:hot?2:loud?1:0));
 std::puts("temperature adapter policy: session bounds, retained events, sound priority passed");
}
