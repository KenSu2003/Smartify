#include "../firmware/SmartifyBracelet/BraceletAlertSettings.h"
#include <cassert>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
using namespace smartify;
static std::vector<uint8_t> field(const std::string& json,const char* key) {
 auto at=json.find(std::string("\"")+key+"\"");assert(at!=std::string::npos);at=json.find('"',json.find(':',at))+1;
 auto end=json.find('"',at);std::vector<uint8_t> bytes;
 for(;at<end;at+=2)bytes.push_back(uint8_t(std::stoul(json.substr(at,2),nullptr,16)));return bytes;
}
int main(){
 const std::string source=__FILE__;std::ifstream file(source.substr(0,source.find_last_of('/'))+"/fixtures/bracelet_alert_settings_v1.json");assert(file.good());
 const std::string json((std::istreambuf_iterator<char>(file)),std::istreambuf_iterator<char>());
 BraceletAlertSettings settings;settings.observe("com.apple.MobileSMS","Messages");uint8_t actual[20];
 auto control=field(json,"selectControlHex");settings.control(control.data(),control.size(),0,true);settings.status(actual);auto expected=field(json,"statusHex");assert(expected.size()==20 && !memcmp(actual,expected.data(),20));
 settings.data(actual);expected=field(json,"dataHex");assert(expected.size()==20 && !memcmp(actual,expected.data(),20));
 auto record=field(json,"recordHex");std::vector<uint8_t> rebuilt(actual+8,actual+8+actual[1]);
 for(unsigned offset=12,id=43;offset<record.size();offset+=12,++id){uint8_t next[20]={1,3,uint8_t(id),0,0,0,uint8_t(offset)};settings.control(next,20,0,true);settings.data(actual);rebuilt.insert(rebuilt.end(),actual+8,actual+8+actual[1]);}assert(record==rebuilt);
 control=field(json,"setCallsControlHex");settings.control(control.data(),20,0,true);settings.status(actual);expected=field(json,"setCallsPendingStatusHex");assert(!memcmp(actual,expected.data(),20));
 settings.completePersistence(true);settings.status(actual);expected=field(json,"setCallsSavedStatusHex");assert(!memcmp(actual,expected.data(),20));
 control=field(json,"setSourcesControlHex");settings.control(control.data(),20,0,true);settings.status(actual);expected=field(json,"setSourcesPendingStatusHex");assert(!memcmp(actual,expected.data(),20));
 settings.completePersistence(true);settings.status(actual);expected=field(json,"setSourcesSavedStatusHex");assert(!memcmp(actual,expected.data(),20));
 std::puts("PASS: shared Swift/firmware record, chunk, Pending and persisted status fixture bytes");
}
