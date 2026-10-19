#include "../firmware/SmartifyBracelet/EventJournal.h"
#include <cstdio>
static void packet(const smartify::EventJournal::Packet& bytes) {
  std::printf("["); for(size_t i=0;i<bytes.size();++i) std::printf("%s%u",i?",":"",bytes[i]); std::printf("]");
}
int main() {
  smartify::EventJournal journal;
  journal.record(0x1234,1,1,1,1,1000); journal.record(0x1234,1,2,2,0,2000);
  journal.setReceiver(smartify::ReceiverState::ready);
  uint8_t command[20]={1,1,7,0,0,0,9}; journal.control(command,20,9,10000);
  std::printf("{\"snapshot\":"); packet(journal.snapshotBytes()); std::printf(",\"events\":[");
  command[1]=2;
  for(uint8_t seq=1;seq<=2;++seq) { command[14]=seq; journal.control(command,20,9,11000); if(seq>1) std::printf(","); packet(journal.eventBytes()); }
  std::puts("]}");
}
