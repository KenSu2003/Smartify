#include "../firmware/SmartifyBracelet/AncsAppFilter.h"
#include <cstdio>
#include <cstdlib>
#include <vector>
using namespace smartify;
#define CHECK(x) do { if(!(x)) { std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
static std::array<uint8_t,8> notification(uint8_t uid) { return {{0,0,6,1,uid,0,0,0}}; }
static std::vector<uint8_t> reply(uint8_t uid,const char* app) {
  const auto n=std::strlen(app); std::vector<uint8_t> b{0,uid,0,0,0,0,uint8_t(n),uint8_t(n>>8)};
  b.insert(b.end(),app,app+n); return b;
}
int main() {
  AncsAppFilter f; uint8_t request[6],result[8]; auto n=notification(7);
  CHECK(f.offer(n.data(),0)); CHECK(f.request(0,request));
  CHECK(request[0]==0 && request[1]==7 && request[5]==0);
  auto own=reply(7,"edu.duke.smartify.prototype");
  for(auto byte:own) f.data(&byte,1);
  CHECK(f.take(result,50) && (result[1]&1)); // Own-app echo must not vibrate.
  n=notification(8); CHECK(f.offer(n.data(),100)); CHECK(f.request(100,request));
  auto other=reply(8,"com.apple.MobileSMS"); f.data(other.data(),other.size());
  CHECK(f.take(result,150) && result[1]==0 && result[4]==8);
  n=notification(9); CHECK(f.offer(n.data(),200)); CHECK(f.request(200,request));
  auto wrong=reply(10,"com.apple.MobileSMS"); f.data(wrong.data(),wrong.size());
  CHECK(f.take(result,210) && (result[1]&1));
  n=notification(10); CHECK(f.offer(n.data(),300)); CHECK(f.request(300,request));
  CHECK(f.take(result,2300) && (result[1]&1)); // Timed-out identity never falls through.
  n=notification(11); CHECK(f.offer(n.data(),3000)); CHECK(!f.offer(n.data(),3001));
  CHECK(!f.request(5000,request)); CHECK(f.take(result,5000) && (result[1]&1));
  n=notification(12); CHECK(f.offer(n.data(),5100)); CHECK(f.request(5100,request));
  f.reset(); CHECK(!f.take(result,5100)); f.data(other.data(),other.size()); CHECK(!f.take(result,5100));
  std::puts("PASS: ANCS app identity, fragmented responses, own-app filtering, mismatches, timeout and session reset");
}
