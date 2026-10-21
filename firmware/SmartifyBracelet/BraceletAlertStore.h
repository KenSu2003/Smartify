#pragma once
#include <FlashStorage.h>
#include "BraceletAlertSettings.h"
namespace smartify {
// Raw flash access avoids a second 4 KB policy and large pass-by-value stack frames.
Flash(alertPolicyA,sizeof(AlertPolicyRecord));
Flash(alertPolicyB,sizeof(AlertPolicyRecord));
class BraceletAlertStore {
public:
 explicit BraceletAlertStore(BraceletAlertSettings& settings):settings_(settings){}
 void load(uint32_t bond) {
   settings_.resetForBond();
   const auto& a=*reinterpret_cast<const AlertPolicyRecord*>(_dataalertPolicyA);
   const auto& b=*reinterpret_cast<const AlertPolicyRecord*>(_dataalertPolicyB);
   const bool va=a.valid(bond),vb=b.valid(bond);
   slotB_=vb && (!va || int32_t(b.revision-a.revision)>0);
   if(va || vb)std::memcpy(&settings_.loadBuffer(),slotB_?&b:&a,sizeof(AlertPolicyRecord));else settings_.defaults(bond);
 }
 void flush(bool motorActive) {
   if(!settings_.persistencePending() || motorActive)return;
   const auto& candidate=settings_.preparePersistence();auto& target=slotB_?alertPolicyA:alertPolicyB;
   target.erase();target.write(&candidate);
   const auto& check=*reinterpret_cast<const AlertPolicyRecord*>(slotB_?_dataalertPolicyA:_dataalertPolicyB);
   const bool success=check.valid(candidate.bond) && check.checksum==candidate.checksum;
   settings_.completePersistence(success);if(success)slotB_=!slotB_;
 }
private:
 BraceletAlertSettings& settings_;bool slotB_=false;
};
}
