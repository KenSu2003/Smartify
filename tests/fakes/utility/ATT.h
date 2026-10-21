#pragma once
#include <ArduinoBLE.h>
struct FakeATT {
 uint16_t connectionHandle(uint8_t,const uint8_t*) const { return BLE.linked?1:0xffff; }
 bool connected(uint16_t handle) const { return handle==1 && BLE.linked; }
 bool paired(uint16_t handle) const { return connected(handle) && BLE.encrypted; }
};
static FakeATT ATT;
