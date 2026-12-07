#pragma once
#include <cstdint>
namespace smartify {
enum class HapticPattern : uint8_t { sound=1, doorbell=2, fire=3, call=4, notification=5, wake=6 };
struct HapticPhase { bool on; uint32_t pulse; };
struct HapticRhythm {
  const uint16_t* steps;
  uint8_t count;
  uint16_t period;
  uint16_t duration;
};
inline HapticRhythm hapticRhythm(HapticPattern pattern) {
  static const uint16_t sound[]={1000,500,250,1250};
  static const uint16_t doorbell[]={250,350,250,1650};
  static const uint16_t fire[]={450,250,450,250,450,650};
  static const uint16_t call[]={1000,1000};
  static const uint16_t notification[]={250,950};
  static const uint16_t wake[]={2000,3000};
  switch(pattern) {
    case HapticPattern::sound:return {sound,4,3000,5000};
    case HapticPattern::doorbell:return {doorbell,4,2500,5000};
    case HapticPattern::fire:return {fire,6,2500,5000};
    case HapticPattern::call:return {call,2,2000,5000};
    case HapticPattern::notification:return {notification,2,1200,1200};
    case HapticPattern::wake:return {wake,2,5000,5000};
  }
  return {nullptr,0,1,0};
}
inline HapticPhase hapticPhase(HapticPattern pattern,uint64_t elapsed) {
  const auto rhythm=hapticRhythm(pattern);
  if(elapsed>=rhythm.duration)return {false,0};
  uint32_t phase=uint32_t(elapsed%rhythm.period);
  const uint32_t group=uint32_t(elapsed/rhythm.period);
  for(uint8_t step=0;step<rhythm.count;++step) {
    if(phase<rhythm.steps[step])return {step%2==0,group*(rhythm.count/2)+step/2};
    phase-=rhythm.steps[step];
  }
  return {false,0};
}
inline HapticPattern householdPattern(uint8_t kind) {
  return kind==1?HapticPattern::doorbell:kind==2?HapticPattern::fire:HapticPattern::sound;
}
}
