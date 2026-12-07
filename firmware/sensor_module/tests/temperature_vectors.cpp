#include "../TemperatureControl.h"
#include <cstdio>
using namespace smartify::temperature;
struct Memory { bool load(Configuration&) { return false; } bool save(const Configuration&) { return true; } };
void print(const char* name,const Packet& p) { std::printf("%s ",name);for(auto b:p)std::printf("%02x",b);std::puts(""); }
int main() {
  Memory m;TemperatureControl<Memory> control(m);
  print("capabilities",capabilities(0xff0e0e13));print("default",control.snapshot());
  Packet command{{1,1,7,0,0,0,0,0,0,0,0xc2,1,1,0,0,0,0,0,0,0}};
  print("command",command);print("saved",control.receive(command.data(),20,true));
  control.sample(2250,true,1000);print("telemetry",control.telemetry(1100,0));
  writeLE(&command[2],8); writeLE(&command[6],1); writeLE(&command[10],1489,2);
  print("command300F",command); print("saved300F",control.receive(command.data(),20,true));
  writeLE(&command[2],9); writeLE(&command[6],2); writeLE(&command[10],3711,2);
  print("command700F",command); print("saved700F",control.receive(command.data(),20,true));
}
