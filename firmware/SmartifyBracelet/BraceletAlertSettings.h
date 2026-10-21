#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <algorithm>
namespace smartify {
inline bool alertUTF8(const uint8_t* p,size_t n) {
  for(size_t i=0;i<n;) {
    uint32_t c=p[i++]; unsigned rest=0; uint32_t minimum=0;
    if(!c) return false;
    if(c<128) continue;
    if(c>=0xc2 && c<=0xdf) {rest=1;minimum=0x80;c&=31;}
    else if(c>=0xe0 && c<=0xef) {rest=2;minimum=0x800;c&=15;}
    else if(c>=0xf0 && c<=0xf4) {rest=3;minimum=0x10000;c&=7;}
    else return false;
    if(i+rest>n) return false;
    while(rest--) {uint8_t b=p[i++];if((b&0xc0)!=0x80)return false;c=(c<<6)|(b&63);}
    if(c<minimum || c>0x10ffff || (c>=0xd800 && c<=0xdfff)) return false;
  } return true;
}
struct AlertPolicyRecord {
  uint32_t magic=0,bond=0,revision=0;
  uint8_t calls=1,count=0,sources=15,lengths[16]{};
  char ids[16][255]{};
  uint32_t checksum=0;
  uint32_t digest() const {
    uint32_t h=2166136261u; auto add=[&](uint8_t b){h=(h^b)*16777619u;};
    for(auto v:{magic,bond,revision}) for(unsigned i=0;i<4;++i)add(uint8_t(v>>(8*i)));
    add(calls);add(count);add(sources);for(auto n:lengths)add(n);for(auto& id:ids)for(auto c:id)add(uint8_t(c));return h;
  }
  bool valid(uint32_t owner) const {
    if(magic!=0x53415032 || !revision || !owner || bond!=owner || calls>1 || sources>15 || count>16 || checksum!=digest())return false;
    for(unsigned i=0;i<count;++i) {
      if(!lengths[i] || !alertUTF8(reinterpret_cast<const uint8_t*>(ids[i]),lengths[i]))return false;
      for(unsigned j=0;j<i;++j)if(lengths[i]==lengths[j] && !memcmp(ids[i],ids[j],lengths[i]))return false;
    } return true;
  }
};
class BraceletAlertSettings {
public:
  enum Result:uint8_t {OK=0,Invalid=1,Busy=2,StorageError=3,Full=4,Unauthorized=5,NotFound=6,Pending=7};
  uint8_t sourcesAllowed() const {return policy_.sources;}
  uint8_t effectiveSourcesAllowed() const {return pending_ && pendingControl_[1]==8 ? uint8_t(policy_.sources & pendingControl_[6]) : policy_.sources;}
  bool callsAllowed() const {return policy_.calls!=0;}
  bool allowed(const char* id) const {return find(id,std::strlen(id))<0;}
  bool forwardingAllowed(const char* id) const {return allowed(id) && (!pendingDisabledApp() || std::strcmp(id,pendingDisabledApp()));}
  const AlertPolicyRecord& record() const {return policy_;}
  AlertPolicyRecord& loadBuffer() {return policy_;}
  void resetForBond() {pending_=staged_=false;disconnected();}
  void defaults(uint32_t bond) {policy_.magic=policy_.revision=policy_.checksum=0;policy_.bond=bond;policy_.calls=1;policy_.count=0;policy_.sources=15;std::memset(policy_.lengths,0,sizeof(policy_.lengths));std::memset(policy_.ids,0,sizeof(policy_.ids));}
  bool persistencePending() const {return pending_;}
  bool pendingDisablesCalls() const {return pending_ && pendingControl_[1]==4 && !pendingControl_[6];}
  const char* pendingDisabledApp() const {return pending_ && pendingControl_[1]==7 && !editAllowed_?edit_:nullptr;}
  void tick(uint32_t now) {if(editActive_ && uint32_t(now-editAt_)>=10000)editActive_=false;}
  void disconnected() {count_=0;++catalogRevision_;selectedLength_=0;last_.fill(0);lastID_=0;++session_;result_=OK;editActive_=false;data_.fill(0);data_[0]=1;}
  void observe(const char* id,const char* name) {
    const size_t n=std::strlen(id);if(!n || n>255 || !alertUTF8(reinterpret_cast<const uint8_t*>(id),n))return;
    int index=catalogIndex(id);bool changed=false;
    if(index<0) {
      if(count_==4) {for(unsigned i=1;i<4;++i)catalog_[i-1]=catalog_[i];--count_;}
      index=count_++;catalog_[index]=Catalog{};std::memcpy(catalog_[index].id,id,n+1);changed=true;
    }
    if(index<int(count_)-1) {
      const Catalog recent=catalog_[index];
      for(unsigned i=unsigned(index)+1;i<count_;++i)catalog_[i-1]=catalog_[i];
      catalog_[count_-1]=recent;index=count_-1;changed=true;
    }
    auto& c=catalog_[index];
    size_t len=std::strlen(name);len=std::min(size_t(80),len);
    while(len && !alertUTF8(reinterpret_cast<const uint8_t*>(name),len))--len;
    if(len && (std::strlen(c.name)!=len || std::memcmp(c.name,name,len))) {std::memcpy(c.name,name,len);c.name[len]=0;changed=true;}
    if(changed)++catalogRevision_;
  }
  bool needsName(const char* id) const {int i=catalogIndex(id);return i>=0 && !catalog_[i].requested;}
  void requestedName(const char* id) {int i=catalogIndex(id);if(i>=0)catalog_[i].requested=true;}
  void status(uint8_t out[20]) const {
    std::memset(out,0,20);out[0]=1;out[1]=last_[1];std::memcpy(out+2,last_.data()+2,4);out[6]=result_;out[7]=policy_.calls;out[8]=count_;out[9]=policy_.count;put32(out+10,catalogRevision_);put32(out+14,policy_.revision);out[18]=policy_.sources;
  }
  void data(uint8_t out[20]) const {std::memcpy(out,data_.data(),20);}
  void control(const uint8_t* b,size_t n,uint32_t now,bool authenticated) {
    tick(now);if(!b || n!=20)return;
    const uint32_t id=get32(b+2),old=lastID_;
    if(!authenticated) {report(b,Unauthorized);return;}
    if(id==old && old && !std::memcmp(b,cached_.data(),20)) {last_=cached_;result_=cachedResult_;return;}
    if(b[0]!=1 || !id || id<=old || b[1]<1 || b[1]>8) {report(b,Invalid);return;}
    lastID_=id;
    ResultCache cache{*this};
    if(pending_) {report(b,Busy);return;}
    // Invalid requests consume their ID, preventing stale writes from being retried as new edits.
    report(b,Invalid);const uint8_t op=b[1];size_t used=6;
    if(op<=3)used=8;else if(op==4 || op==8)used=7;else if(op==5)used=9;else if(op==6)used=20;
    for(size_t i=used;i<20;++i)if(b[i])return;
    const uint16_t value=uint16_t(b[6])|uint16_t(b[7])<<8;
    if(op==1 || op==2) {
      if(value>=(op==1?count_:policy_.count)){result_=NotFound;return;}
      const char* app=op==1?catalog_[value].id:policy_.ids[value];const size_t len=op==1?std::strlen(app):policy_.lengths[value];
      const char* name=op==1?catalog_[value].name:"";const size_t nameLen=std::strlen(name);
      selectedLength_=uint16_t(5+len+nameLen);selected_[0]=uint8_t(len);selected_[1]=0;selected_[2]=uint8_t(nameLen);selected_[3]=0;selected_[4]=op==1?allowed(app):0;
      std::memcpy(selected_.data()+5,app,len);std::memcpy(selected_.data()+5+len,name,nameLen);chunk(0,id);result_=OK;
    } else if(op==3) {
      if(!selectedLength_ || value>=selectedLength_)return;
      chunk(value,id);result_=OK;
    } else if(op==4) {
      if(b[6]>1)return;
      startPersistence();
    } else if(op==5) {
      const uint16_t len=uint16_t(b[7])|uint16_t(b[8])<<8;
      if(b[6]>1 || !len || len>255)return;
      editAllowed_=b[6];editLength_=len;editReceived_=0;editAt_=now;editActive_=true;result_=OK;
    } else if(op==6) {
      if(!editActive_ || value!=editReceived_ || value>=editLength_)return;
      size_t amount=std::min(size_t(12),size_t(editLength_-editReceived_));
      for(size_t i=amount;i<12;++i)if(b[8+i])return;
      std::memcpy(edit_+editReceived_,b+8,amount);editReceived_+=amount;edit_[editReceived_]=0;result_=OK;
    } else if(op==8) {
      if(b[6]>15)return;
      startPersistence();
    } else {
      if(!editActive_ || editReceived_!=editLength_ || !alertUTF8(reinterpret_cast<const uint8_t*>(edit_),editLength_))return;
      editIndex_=find(edit_,editLength_);
      if(!editAllowed_ && editIndex_<0 && policy_.count==16){result_=Full;return;}
      startPersistence();editActive_=false;
    }
  }
  const AlertPolicyRecord& preparePersistence() {
    if(!pending_ || staged_)return policy_;
    staged_=true;oldCalls_=policy_.calls;oldSources_=policy_.sources;oldRevision_=policy_.revision;
    if(pendingControl_[1]==4)policy_.calls=pendingControl_[6];
    else if(pendingControl_[1]==8)policy_.sources=pendingControl_[6];
    else if(editAllowed_ && editIndex_>=0) {
      for(int i=editIndex_;i<int(policy_.count)-1;++i){policy_.lengths[i]=policy_.lengths[i+1];std::memcpy(policy_.ids[i],policy_.ids[i+1],255);}--policy_.count;
      policy_.lengths[policy_.count]=0;std::memset(policy_.ids[policy_.count],0,255);
    } else if(!editAllowed_ && editIndex_<0) {policy_.lengths[policy_.count]=uint8_t(editLength_);std::memcpy(policy_.ids[policy_.count++],edit_,editLength_);}
    policy_.magic=0x53415032;policy_.revision=policy_.revision==UINT32_MAX?1:policy_.revision+1;policy_.checksum=policy_.digest();return policy_;
  }
  void completePersistence(bool success) {
    if(!pending_)return;
    if(success)preparePersistence();
    else if(staged_) {
      if(pendingControl_[1]==7 && editAllowed_ && editIndex_>=0) {
        for(int i=policy_.count;i>editIndex_;--i){policy_.lengths[i]=policy_.lengths[i-1];std::memcpy(policy_.ids[i],policy_.ids[i-1],255);}
        policy_.lengths[editIndex_]=uint8_t(editLength_);std::memset(policy_.ids[editIndex_],0,255);std::memcpy(policy_.ids[editIndex_],edit_,editLength_);++policy_.count;
      } else if(pendingControl_[1]==7 && !editAllowed_ && editIndex_<0){--policy_.count;policy_.lengths[policy_.count]=0;std::memset(policy_.ids[policy_.count],0,255);}
      policy_.calls=oldCalls_;policy_.sources=oldSources_;policy_.revision=oldRevision_;policy_.checksum=policy_.digest();
    }
    pending_=staged_=false;
    if(pendingSession_==session_) {last_=pendingControl_;result_=success?OK:StorageError;if(get32(pendingControl_.data()+2)==lastID_)cachedResult_=result_;}
  }
private:
  struct ResultCache {BraceletAlertSettings& s;~ResultCache(){s.cached_=s.last_;s.cachedResult_=s.result_;}};
  struct Catalog {char id[256]{},name[81]{};bool requested=false;};
  int catalogIndex(const char* id) const {for(unsigned i=0;i<count_;++i)if(!std::strcmp(catalog_[i].id,id))return int(i);return -1;}
  int find(const char* id,size_t n) const {for(unsigned i=0;i<policy_.count;++i)if(policy_.lengths[i]==n && !std::memcmp(policy_.ids[i],id,n))return int(i);return -1;}
  static uint32_t get32(const uint8_t* b){return uint32_t(b[0])|uint32_t(b[1])<<8|uint32_t(b[2])<<16|uint32_t(b[3])<<24;}
  static void put32(uint8_t* b,uint32_t v){for(unsigned i=0;i<4;++i)b[i]=uint8_t(v>>(8*i));}
  void startPersistence(){pendingControl_=last_;pendingSession_=session_;pending_=true;result_=Pending;}
  void report(const uint8_t* b,Result r){std::memcpy(last_.data(),b,20);result_=r;}
  void chunk(uint16_t offset,uint32_t id){data_.fill(0);data_[0]=1;data_[1]=uint8_t(std::min(size_t(12),size_t(selectedLength_-offset)));put32(data_.data()+2,id);data_[6]=uint8_t(selectedLength_);data_[7]=uint8_t(selectedLength_>>8);std::memcpy(data_.data()+8,selected_.data()+offset,data_[1]);}
  AlertPolicyRecord policy_{};
  Catalog catalog_[4]{};
  std::array<uint8_t,340> selected_{};
  std::array<uint8_t,20> last_{},data_{},pendingControl_{},cached_{};
  char edit_[256]{};
  uint32_t catalogRevision_=0,editAt_=0,oldRevision_=0,lastID_=0,session_=0,pendingSession_=0;
  uint16_t selectedLength_=0,editLength_=0,editReceived_=0;
  int editIndex_=-1;
  uint8_t count_=0,oldCalls_=1,oldSources_=15;
  Result result_=OK,cachedResult_=OK;
  bool pending_=false,staged_=false,editActive_=false,editAllowed_=true;
};
}
