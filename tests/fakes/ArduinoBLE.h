#pragma once
#include "Arduino.h"
#include <array>
#include <memory>
#include <vector>
enum { BLERead=1, BLEWrite=2, BLENotify=4, BLEEncryption=8, BLEDiscovered=4, BLEConnected=1, BLEDisconnected=2, BLEWritten=3, BLEUpdated=3, NO=0, ONCE=2 };
struct BLECharacteristic;
struct BLEDevice {
 std::string name; std::array<uint8_t,24> advertised{}; int advertisedSize=0;
 std::string localName() const { return name; }
 int manufacturerDataLength() const { return advertisedSize; }
 int manufacturerData(uint8_t* b,int n) const { int count=std::min(n,advertisedSize); std::memcpy(b,advertised.data(),count); return count; }
 std::string address() const { return "01:02:03:04:05:06"; }
 bool connected() const;
 bool discoverAttributes();
 BLECharacteristic characteristic(const char* uuid);
};
struct RemoteCharacteristic {
 std::array<uint8_t,64> data{}; size_t length=0;
 void (*onWrite)(const uint8_t*,size_t)=nullptr;
 bool writable=true;
 void (*handler)(BLEDevice,BLECharacteristic)=nullptr;
 bool subscribeOK=true; unsigned subscriptions=0;
};
extern std::shared_ptr<RemoteCharacteristic> fakeSource,fakeChanged,fakeData,fakeControl;
extern void (*duringSubscribe)();
extern void (*duringPaired)();
extern void (*duringDiscovery)();
static void (*beforeLocalWrite)(const char*)=nullptr;
struct BLECharacteristic {
 std::array<uint8_t,32> data{}; size_t length=0;
 std::string uuid; int properties=0;
 void (*localHandler)(BLEDevice,BLECharacteristic)=nullptr;
 std::shared_ptr<RemoteCharacteristic> remote;
 BLECharacteristic()=default;
 BLECharacteristic(const char* id,int flags,int,bool):uuid(id),properties(flags) {}
 explicit BLECharacteristic(std::shared_ptr<RemoteCharacteristic> r):remote(r) {}
 explicit operator bool() const { return bool(remote); }
 int writeValue(const uint8_t* p,size_t n,bool=true) { if(remote) { if(remote->onWrite) remote->onWrite(p,n); return remote->writable; } if(beforeLocalWrite)beforeLocalWrite(uuid.c_str()); std::memcpy(data.data(),p,n); length=n; return 1; }
 bool canWrite() { return remote && remote->writable; }
 int readValue(uint8_t* p,size_t n) { size_t size=length<n?length:n; std::memcpy(p,data.data(),size); return int(size); }
 const uint8_t* value() const { return remote?remote->data.data():data.data(); }
 int valueLength() const { return int(remote?remote->length:length); }
 void setEventHandler(int,void(*handler)(BLEDevice,BLECharacteristic)) { if(remote) remote->handler=handler; else localHandler=handler; }
 bool canSubscribe() const { return bool(remote); }
 bool subscribe() { if(!remote) return false; ++remote->subscriptions; if(duringSubscribe) duringSubscribe(); return remote->subscribeOK; }
};
struct BLEService {
 std::vector<BLECharacteristic*> characteristics;
 explicit BLEService(const char*) {}
 void addCharacteristic(BLECharacteristic& value) { characteristics.push_back(&value); }
};
struct FakeBLE {
 unsigned beginCalls=0, endCalls=0, beginFailures=0, services=0, advertiseCalls=0, advertiseFailures=0;
 bool scanOK=true, scanning=false; unsigned scans=0;
 bool advertiseRequiresIdleScan=false;
 int scan(bool duplicates) { ++scans; scanning=scanOK && duplicates; return scanning; }
 void stopScan() { scanning=false; }
 bool linked=false,encrypted=false,discoveryOK=true,advertising=false;
 unsigned discoveries=0; uint8_t pairable=0;
 bool begin() { ++beginCalls; if(beginFailures) { --beginFailures; return false; } return true; }
 void end() { ++endCalls; scanning=advertising=linked=false; }
 void setLocalName(const char*) {}
 void setDeviceName(const char*) {}
 void setAdvertisedService(BLEService&) {}
 void setAdvertisingInterval(int) {}
 void setConnectionInterval(int,int) {}
 void setTimeout(unsigned long) {}
 void setPairable(uint8_t v) { pairable=v; }
 bool paired() { if(duringPaired) {auto f=duringPaired; duringPaired=nullptr; f();} return encrypted; }
 void setStoreIRK(int(*)(uint8_t*,uint8_t*)) {}
 void setStoreLTK(int(*)(uint8_t*,uint8_t*)) {}
 void setGetLTK(int(*)(uint8_t*,uint8_t*)) {}
 void setGetIRKs(int(*)(uint8_t*,uint8_t**,uint8_t***,uint8_t***)) {}
 void addService(BLEService&) { ++services; }
 void setEventHandler(int,void(*)(BLEDevice)) {}
 bool advertise() { ++advertiseCalls; if(advertiseRequiresIdleScan && scanning) return false; if(advertiseFailures) { --advertiseFailures; return false; } advertising=true; return true; }
 void stopAdvertise() { advertising=false; }
 bool connected() { return linked; }
 void disconnect() { linked=false; }
 void poll() {}
};
extern FakeBLE BLE;
inline bool BLEDevice::connected() const { return BLE.linked; }
inline bool BLEDevice::discoverAttributes() { ++BLE.discoveries; if(duringDiscovery) duringDiscovery(); return BLE.discoveryOK; }
inline BLECharacteristic BLEDevice::characteristic(const char* uuid) { return BLECharacteristic(!strcmp(uuid,"2A05")?fakeChanged:!strcmp(uuid,"22EAC6E9-24D6-4BB5-BE44-B36ACE7C7BFB")?fakeData:!strcmp(uuid,"69D1D8F3-45E1-49A8-9821-9BBDFDAAD9D9")?fakeControl:fakeSource); }
