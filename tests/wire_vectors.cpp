// Emits the real firmware's bytes for the Swift package compatibility test.
#include "../firmware/SmartifyBracelet/PhoneLink.h"
#include <cstdio>
#include <array>
static void hex(const uint8_t* p) { for(int i=0;i<20;++i) std::printf("%02x",p[i]); }
int main() {
  smartify::PhoneLink link(true); link.enterSetup(0); link.connect(0);
  uint8_t info[20]; link.deviceInfo(0x12345678,0x0807060504030201ull,info);
  std::array<uint8_t,20> command={1,4,42,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0};
  auto ok=link.command(command.data(),20,0);
  auto duplicate=link.command(command.data(),20,100);
  command[2]=43; auto busy=link.command(command.data(),20,100);
  command[2]=42;
  std::printf("{\n  \"deviceInfo\": \""); hex(info);
  std::printf("\",\n  \"command\": \""); hex(command.data());
  std::printf("\",\n  \"accepted\": \""); hex(ok.bytes.data());
  std::printf("\",\n  \"duplicate\": \""); hex(duplicate.bytes.data());
  std::printf("\",\n  \"busy\": \""); hex(busy.bytes.data());
  command[2]=44; command[10]=1;
  auto slow=link.command(command.data(),20,6000);
  std::printf("\",\n  \"slowCommand\": \""); hex(command.data());
  std::printf("\",\n  \"slowAccepted\": \""); hex(slow.bytes.data());
  command[2]=45; command[10]=3;
  auto fast=link.command(command.data(),20,12000);
  std::printf("\",\n  \"fastCommand\": \""); hex(command.data());
  std::printf("\",\n  \"fastAccepted\": \""); hex(fast.bytes.data());
  link.disconnect(); link.deviceInfo(0x12345678,0x0807060504030201ull,info);
  std::printf("\",\n  \"afterDisconnect\": \""); hex(info);
  std::printf("\"\n}\n");
}
