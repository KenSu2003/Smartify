#include <ArduinoBLE.h>
#include <AES.h>
#include <utility/HCI.h>
#include <utility/HCITransport.h>
#include <cassert>
#include <deque>
#include <cstring>
#include <iostream>

// Exercise the actual library with a controller that batches HCI events like SPI.
class BatchedController:public HCITransportInterface {
public:
 std::deque<uint8_t> bytes;
 bool realAES=false;
 int begin() override { return 1; } void end() override {} void wait(unsigned long) override {}
 int available() override { return !bytes.empty(); } int peek() override { return bytes.front(); }
 int read() override { auto b=bytes.front();bytes.pop_front();return b; }
 void append(std::initializer_list<uint8_t> packet) { for(auto b:packet)bytes.push_back(b); }
 size_t write(const uint8_t* data,size_t n) override {
  assert(n>=4 && data[0]==1);
  append({4,0x0e,20,1,data[1],data[2],0});
  uint8_t out[16]{};
  if(realAES && data[1]==0x17 && data[2]==0x20) {
   assert(n==36);uint8_t key[16],plain[16];
   for(unsigned i=0;i<16;++i){key[i]=data[19-i];plain[i]=data[35-i];}
   AES128 aes;aes.setKey(key,16);aes.encryptBlock(out,plain);
   for(unsigned i=0;i<16;++i)bytes.push_back(out[15-i]);
  } else { for(unsigned i=0;i<16;++i)bytes.push_back(i+1); }
  // Completion of an unrelated ACL transmission arrives in the same read batch.
  append({4,0x13,5,1,1,0,1,0});
  return n;
 }
} controller;
HCITransportInterface& HCITransport=controller;
bool gotPeer=false;
void connected(BLEDevice peer) { gotPeer=peer.address()=="06:05:04:03:02:01"; }
int identities(uint8_t* count,uint8_t** types,uint8_t*** addresses,uint8_t*** keys) {
 uint8_t key[16]{},plain[16]{},cipher[16]{},status=0;
 HCI.leEncrypt(key,plain,&status,cipher); // nested poll during address resolution
 *count=0;*types=nullptr;*addresses=nullptr;*keys=nullptr;return 1;
}
const uint8_t identity[6]={6,5,4,3,2,1};
const uint8_t publicIRK[16]={0xec,0x02,0x34,0xa3,0x57,0xc8,0xad,0x05,0x34,0x10,0x10,0xa6,0x0a,0x39,0x7d,0x9b};
bool gotOwnerKey=false;
int storedIdentity(uint8_t* count,uint8_t** types,uint8_t*** addresses,uint8_t*** keys) {
 *count=1;*types=new uint8_t[1]{0};*addresses=new uint8_t*[1]{new uint8_t[6]};*keys=new uint8_t*[1]{new uint8_t[16]};
 std::memcpy((*addresses)[0],identity,6);std::memcpy((*keys)[0],publicIRK,16);return 1;
}
int ownerKey(uint8_t* address,uint8_t* key) {
 if(std::memcmp(address,identity,6)) { std::cerr<<"FAIL: key request arrived before private address resolution completed\n";std::exit(1); }
 gotOwnerKey=true;std::memset(key,1,16);return 1;
}
int main() {
 HCI.begin();
 if(std::getenv("SMARTIFY_BLE_TEST_CASE") && std::strcmp(std::getenv("SMARTIFY_BLE_TEST_CASE"),"reconnect")==0) {
  controller.realAES=true;BLE.setGetIRKs(storedIdentity);BLE.setGetLTK(ownerKey);
  // Bluetooth public ah test vector: prand708194 + hash0dfbaa; wire order reversed.
  controller.append({4,0x3e,19,1,0,1,0,1,1,0xaa,0xfb,0x0d,0x94,0x81,0x70,12,0,0,0,100,0,0});
  // A bonded central requests its key immediately after the connection event.
  controller.append({4,0x3e,13,5,1,0,0,0,0,0,0,0,0,0,0,0});
  HCI.poll();assert(gotOwnerKey);std::cout<<"BLE private-address reconnect ordering: passed\n";
 } else if(std::getenv("SMARTIFY_BLE_TEST_CASE") && std::strcmp(std::getenv("SMARTIFY_BLE_TEST_CASE"),"connection")==0) {
  BLE.setEventHandler(BLEConnected,connected);BLE.setGetIRKs(identities);
  controller.append({4,0x3e,19,1,0,1,0,0,1,1,2,3,4,5,6,12,0,0,0,100,0,0});
  HCI.poll();assert(gotPeer && "Nested HCI command corrupted the connected peer address");
  std::cout<<"BLE nested connection packet: passed\n";
 } else {
  uint8_t key[16]{},plain[16]{},cipher[16]{},status=0;
  assert(HCI.leEncrypt(key,plain,&status,cipher)==1);
  for(unsigned i=0;i<16;++i)assert(cipher[i]==16-i && "Later event overwrote command response");
  std::cout<<"BLE batched command response: passed\n";
 }
}
