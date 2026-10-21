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
  BraceletAlertSettings settings; AncsAppFilter f; uint8_t request[6],result[8]; auto n=notification(7);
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
  CHECK(f.request(5000,request)); other=reply(11,"com.apple.MobileSMS"); f.data(other.data(),other.size()); CHECK(f.take(result,5000) && (result[1]&1));
  n=notification(12); CHECK(f.offer(n.data(),5100)); CHECK(f.request(5100,request));
  f.reset(); CHECK(!f.take(result,5100)); f.data(other.data(),other.size()); CHECK(!f.take(result,5100));
  f.settings(&settings); n=notification(20); CHECK(f.offer(n.data(),6000)); CHECK(f.request(6000,request));
  other=reply(20,"com.example.LongApplicationIdentifier"); f.data(other.data(),other.size());
  CHECK(f.take(result,6010) && !std::strcmp(f.appIdentifier(),"com.example.LongApplicationIdentifier"));
  uint8_t nameRequest[258]; size_t requestSize=0; CHECK(f.requestName(6010,nameRequest,requestSize));
  CHECK(nameRequest[0]==1 && nameRequest[requestSize-1]==0);
  std::vector<uint8_t> name{1}; const char* app="com.example.LongApplicationIdentifier";
  name.insert(name.end(),app,app+std::strlen(app)+1);name.push_back(0);name.push_back(5);name.push_back(0);
  const char* title="Mail!";name.insert(name.end(),title,title+5);
  for(auto byte:name)f.data(&byte,1);
  uint8_t status[20];settings.status(status);CHECK(status[8]>=1);
  n=notification(21);CHECK(f.offer(n.data(),6100));CHECK(f.request(6100,request));f.remove(21);
  other=reply(21,"com.apple.MobileSMS");f.data(other.data(),other.size());CHECK(f.take(result,6110) && (result[1]&1));
  f.reset();settings.disconnected();n=notification(22);CHECK(f.offer(n.data(),6200));CHECK(f.request(6200,request));
  other=reply(22,"utf8");f.data(other.data(),other.size());CHECK(f.take(result,6201));CHECK(f.requestName(6201,nameRequest,requestSize));
  const uint8_t malformed[]={1,'u','t','f','8',0,0,3,0,'A',0xc0,0x80};f.data(malformed,sizeof(malformed));
  uint8_t select[20]={1,1,1};settings.control(select,20,6202,true);settings.data(status);CHECK(status[10]==0);
  uint8_t begin[20]={1,5,2,0,0,0,0,4};settings.control(begin,20,6300,true);
  uint8_t append[20]={1,6,3,0,0,0,0,0,'u','t','f','8'};settings.control(append,20,6300,true);
  uint8_t save[20]={1,7,4};settings.control(save,20,6300,true);
  n=notification(23);CHECK(f.offer(n.data(),6300));CHECK(f.request(6300,request));other=reply(23,"utf8");f.data(other.data(),other.size());CHECK(f.take(result,6301) && (result[1]&1));
  AncsAppFilter bounded;
  for(uint8_t id=1;id<=8;++id){n=notification(id);CHECK(bounded.offer(n.data(),0));}
  n=notification(9);CHECK(!bounded.offer(n.data(),0));bounded.reset();CHECK(bounded.offer(n.data(),0));
  std::puts("PASS: ANCS app identity, fragmented responses, own-app filtering, mismatches, timeout and session reset");
}
