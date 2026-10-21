#include "../firmware/SmartifyBracelet/BraceletAlertSettings.h"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <vector>
using namespace smartify;
static std::array<uint8_t,20> command(uint8_t op,uint32_t id) { std::array<uint8_t,20>b{}; b[0]=1;b[1]=op;for(int i=0;i<4;++i)b[2+i]=uint8_t(id>>(8*i));return b; }
int main() {
 BraceletAlertSettings s; uint32_t request=0; uint8_t status[20],data[20];
 auto run=[&](std::array<uint8_t,20>b,bool auth=true,uint32_t now=0){s.control(b.data(),20,now,auth);s.status(status);return status[6];};
 auto edit=[&](const char* app,bool allowed){size_t n=strlen(app);auto b=command(5,++request);b[6]=allowed;b[7]=uint8_t(n);b[8]=uint8_t(n>>8);assert(run(b)==0);for(size_t p=0;p<n;p+=12){b=command(6,++request);b[6]=uint8_t(p);b[7]=uint8_t(p>>8);memcpy(b.data()+8,app+p,std::min(size_t(12),n-p));assert(run(b)==0);}return run(command(7,++request));};
 assert(s.callsAllowed() && s.allowed("com.apple.MobileSMS"));
 auto b=command(4,++request);b[6]=0;assert(run(b,false)==5);assert(s.callsAllowed());
 b=command(4,++request); assert(run(b)==7 && s.callsAllowed());s.completePersistence(false);assert(s.callsAllowed());s.status(status);assert(status[6]==3);
 b=command(4,++request);assert(run(b)==7);s.completePersistence(true);assert(!s.callsAllowed()); assert(run(b)==0);b[6]=1;assert(run(b)==1);
 assert(edit("com.apple.MobileSMS",false)==7);assert(s.allowed("com.apple.MobileSMS"));s.completePersistence(true);assert(!s.allowed("com.apple.MobileSMS"));
 s.observe("com.apple.MobileSMS","Messages");b=command(1,++request);assert(run(b)==0);s.data(data);assert(data[0]==1 && data[1]==12 && data[6]==32 && data[8]==19 && data[12]==0);
 s.observe("other","Other");s.data(data);assert(data[6]==32); // Selected bytes stay frozen.
 for(int i=1;i<16;++i){char app[16];snprintf(app,sizeof(app),"app.%d",i);assert(edit(app,false)==7);s.completePersistence(true);}assert(edit("overflow",false)==4);assert(s.allowed("overflow"));
 assert(edit("com.apple.MobileSMS",true)==7);s.completePersistence(false);assert(!s.allowed("com.apple.MobileSMS"));
 b=command(5,++request);b[7]=4;assert(run(b)==0);b=command(6,++request);b[6]=1;assert(run(b)==1);assert(run(command(7,++request))==1);
 b=command(5,++request);b[7]=2;assert(run(b)==0);b=command(6,++request);b[8]=0xc0;b[9]=0x80;assert(run(b)==0);assert(run(command(7,++request))==1);
 s.disconnected();assert(run(command(7,1))==1);s.status(status);assert(status[8]==0 && status[9]==16);
 for(int i=0;i<7;++i){char app[12];snprintf(app,sizeof(app),"source.%d",i);s.observe(app,"");}s.status(status);assert(status[8]==4);
 BraceletAlertSettings pending; auto p=command(4,1);p[6]=0;pending.control(p.data(),20,0,true);
 auto busy=command(1,2);pending.control(busy.data(),20,0,true);pending.status(status);assert(status[6]==2 && status[2]==2);
 pending.disconnected();pending.preparePersistence();pending.completePersistence(true);assert(!pending.callsAllowed());pending.status(status);assert(status[2]==0);
 auto later=command(4,1);later[6]=1;pending.control(later.data(),20,0,true);pending.completePersistence(true);assert(pending.callsAllowed());
 BraceletAlertSettings recency;
 for(const char* id:{"A","B","C","D","A","E"})recency.observe(id,"");
 auto selected=command(1,1);assert((recency.control(selected.data(),20,0,true),true));recency.data(data);assert(data[13]=='C');
 recency.disconnected();recency.data(data);assert(data[0]==1 && data[1]==0);
 BraceletAlertSettings maximum;maximum.defaults(99);
 uint32_t maxRequest=0;
 for(unsigned index=0;index<16;++index) {
   char id[256];memset(id,'a'+index,255);id[255]=0;
   auto max=command(5,++maxRequest);max[7]=255;maximum.control(max.data(),20,0,true);
   for(unsigned offset=0;offset<255;offset+=12){max=command(6,++maxRequest);max[6]=uint8_t(offset);memcpy(max.data()+8,id+offset,std::min(size_t(12),size_t(255-offset)));maximum.control(max.data(),20,0,true);}
   max=command(7,++maxRequest);maximum.control(max.data(),20,0,true);maximum.completePersistence(true);assert(!maximum.allowed(id));
 }
 assert(maximum.record().valid(99) && maximum.record().count==16);
 BraceletAlertSettings expiry;auto exp=command(5,1);exp[7]=1;expiry.control(exp.data(),20,0,true);exp=command(6,2);exp[8]='a';expiry.control(exp.data(),20,9999,true);exp=command(7,3);expiry.control(exp.data(),20,10000,true);expiry.status(status);assert(status[6]==1 && !expiry.persistencePending());
 BraceletAlertSettings duplicateBusy;auto first=command(4,1);duplicateBusy.control(first.data(),20,0,true);auto second=command(1,2);duplicateBusy.control(second.data(),20,0,true);duplicateBusy.completePersistence(true);duplicateBusy.control(second.data(),20,0,true);duplicateBusy.status(status);assert(status[6]==2 && status[2]==2);
 BraceletAlertSettings sources;assert(sources.sourcesAllowed()==15 && sources.effectiveSourcesAllowed()==15);
 auto mask=command(8,1);mask[6]=5;sources.control(mask.data(),20,0,true);sources.status(status);assert(status[6]==7 && status[18]==15 && sources.effectiveSourcesAllowed()==5);
 sources.preparePersistence();sources.completePersistence(false);assert(sources.sourcesAllowed()==15 && sources.effectiveSourcesAllowed()==15);
 mask=command(8,2);mask[6]=5;sources.control(mask.data(),20,0,true);sources.completePersistence(true);sources.status(status);assert(status[18]==5 && status[19]==0);
 mask=command(8,3);mask[6]=15;sources.control(mask.data(),20,0,true);assert(sources.effectiveSourcesAllowed()==5);sources.completePersistence(true);assert(sources.sourcesAllowed()==15);
 mask=command(8,4);mask[6]=16;sources.control(mask.data(),20,0,true);sources.status(status);assert(status[6]==1 && !sources.persistencePending());
 mask=command(8,5);mask[6]=0;mask[7]=1;sources.control(mask.data(),20,0,true);sources.status(status);assert(status[6]==1 && sources.sourcesAllowed()==15);
 std::puts("PASS: policy transactions, calls, bounds, UTF-8, frozen catalog, stale controls and persistence failure");
}
