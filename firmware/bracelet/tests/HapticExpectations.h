#pragma once
#include <cstdint>
#include <utility>
#include <vector>
// Independent five-second output traces, written from the interaction specification.
inline std::vector<std::pair<uint32_t,uint32_t>> expectedPulses(unsigned scenario) {
  switch(scenario) {
    case 1: return {{0,1000},{1500,1750},{3000,4000},{4500,4750}};
    case 2: return {{0,250},{600,850},{2500,2750},{3100,3350}};
    case 3: return {{0,450},{700,1150},{1400,1850},{2500,2950},{3200,3650},{3900,4350}};
    case 4: return {{0,1000},{2000,3000},{4000,5000}};
    case 5: return {{0,250}};
    case 6: return {{0,2000}};
    default: return {};
  }
}
inline bool expectedOn(unsigned scenario,uint32_t time) {
  for(const auto& pulse:expectedPulses(scenario))
    if(time>=pulse.first && time<pulse.second)return true;
  return false;
}
