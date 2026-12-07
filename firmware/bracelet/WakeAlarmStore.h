#pragma once
#include <FlashStorage.h>
#include "WakeAlarm.h"
namespace smartify {
Flash(wakeAlarmA,sizeof(WakeAlarmRecord));
Flash(wakeAlarmB,sizeof(WakeAlarmRecord));
class WakeAlarmStore {
public:
  WakeAlarmRecord load() {
    const auto& a=*reinterpret_cast<const WakeAlarmRecord*>(_datawakeAlarmA);
    const auto& b=*reinterpret_cast<const WakeAlarmRecord*>(_datawakeAlarmB);
    slotB_=b.valid() && (!a.valid() || b.revision>a.revision);
    if(a.valid() || b.valid())return slotB_?b:a;
    WakeAlarmRecord empty;empty.seal();return empty;
  }
  bool save(const WakeAlarmRecord& record) {
    if(!record.valid())return false;
    auto& target=slotB_?wakeAlarmA:wakeAlarmB;target.erase();target.write(&record);
    const auto& check=*reinterpret_cast<const WakeAlarmRecord*>(slotB_?_datawakeAlarmA:_datawakeAlarmB);
    if(!check.valid() || std::memcmp(&check,&record,sizeof(record)))return false;
    slotB_=!slotB_;return true;
  }
private: bool slotB_=false;
};
}
