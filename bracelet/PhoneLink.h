#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
namespace smartify {
enum class Mode : uint8_t { normal=1, setup=2, recovering=3, phone=4 };
enum class SetupAccess { timed, continuous };
struct Reply { bool available=false; std::array<uint8_t,20> bytes{}; };
// Phone-link state machine with fixed storage and elapsed-time scheduling.
// All time differences use unsigned subtraction, including millis() wraparound.
class PhoneLink {
public:
  explicit PhoneLink(bool motorReady, bool phoneAlerts=false, SetupAccess access=SetupAccess::timed)
    : access_(access), motorReady_(motorReady), phoneAlerts_(phoneAlerts) {}
  void enterPhone() { mode_=Mode::phone; }
  void leavePhone(uint32_t now) { mode_=Mode::setup; setupStart_=lastCommand_=now; }
  void cancelPreview() { preview_=motor_=false; }
  void setAlarmAllowed(bool allowed) {alarmAllowed_=allowed;if(!allowed && alarmActive())cancelPreview();}
  bool alarmActive() const {return preview_ && alarm_;}
  void setMotorReady(bool ready) { motorReady_=ready; if(!ready) cancelPreview(); }
  void setConcurrentReceiver(bool ready) { concurrentReceiver_=ready; }
  void setExternalMotorBusy(bool busy) { externalBusy_=busy; }
  bool enterSetup(uint32_t now) {
    if (priorityAlert_ || mode_==Mode::setup) return false;
    mode_=Mode::setup; setupStart_=lastCommand_=now; clearSession();
    return true;
  }
  bool connect(uint32_t now) {
    tick(now);
    if ((mode_!=Mode::setup && mode_!=Mode::phone) || connected_) return false;
    clearSession(); connected_=true;
    return true;
  }
  void disconnect() {
    clearSession(); mode_=Mode::recovering;
  }
  void tick(uint32_t now) {
    if (access_==SetupAccess::timed && mode_==Mode::setup && (uint32_t(now-setupStart_)>=60000u || uint32_t(now-lastCommand_)>=30000u)) {
      disconnect(); return;
    }
    if (!preview_) { motor_=false; return; }
    const uint32_t elapsed=now-previewStart_;
    if (elapsed>=5000u) { preview_=motor_=false; return; }
    const uint32_t cycle=elapsed/period_;
    const bool on=elapsed%period_<period_/2;
    // Skip missed cycles. A new ON phase needs a fresh driver trigger.
    if (on && (!motor_ || cycle!=pulseCycle_)) ++motorTrigger_;
    pulseCycle_=cycle; motor_=on;
  }
  // The alert arbiter calls this before taking control of the motor.
  // Keep the connection while household playback owns the motor.
  void setPriorityAlert(bool active) {
    priorityAlert_=active;
    if (active) cancelPreview();
  }
  Reply command(const uint8_t* bytes,size_t size,uint32_t now) {
    tick(now);
    if (!connected_ || !bytes || size!=20) return {};
    const uint32_t id=read32(bytes+2);
    if (!id) return {};
    // Resolve duplicates before BUSY/validation to return the original result.
    for (const auto& entry:cache_) {
      if (entry.id==id) {
        if (std::memcmp(bytes,entry.command.data(),20)!=0) return result(bytes,1);
        if (validPreview(bytes)) lastCommand_=now;
        return entry.reply;
      }
    }
    // iPhone IDs increase monotonically per connection. Reject evicted/out-of-order IDs.
    if (id<=highestID_) return result(bytes,1);
    highestID_=id;
    uint8_t status=0;
    if (bytes[0]!=1 || bytes[18] || bytes[19]) status=1;
    else if (bytes[1]!=4 && bytes[1]!=7) status=6;
    else if (!validPreview(bytes)) status=1;
    else {
      lastCommand_=now;
      if ((mode_!=Mode::setup && mode_!=Mode::phone) || priorityAlert_ || preview_ || externalBusy_) status=3;
      else if (!motorReady_ || (bytes[1]==7 && !alarmAllowed_)) status=6;
      else {
        const uint32_t periods[]={600,300,150};
        period_=periods[read32(bytes+10)-1];
        previewStart_=now; pulseCycle_=0; preview_=motor_=true; alarm_=bytes[1]==7; ++motorTrigger_;
      }
    }
    Reply reply=result(bytes,status);
    Entry& slot=cache_[nextSlot_];
    slot.id=id; std::memcpy(slot.command.data(),bytes,20); slot.reply=reply;
    nextSlot_=(nextSlot_+1)%cache_.size();
    return reply;
  }
  void deviceInfo(uint32_t source,uint64_t boot,uint8_t out[20]) const {
    std::memset(out,0,20); out[0]=1; out[1]=3;
    for (int i=0;i<4;++i) out[2+i]=uint8_t(source>>(8*i));
    for (int i=0;i<8;++i) out[6+i]=uint8_t(boot>>(8*i));
    out[14]=(concurrentReceiver_?1:0) | (motorReady_?2:0) | (phoneAlerts_?4:0);
    out[16]=2; out[17]=static_cast<uint8_t>(mode_);
  }
  Mode mode() const { return mode_; }
  bool motorOn() const { return motor_; }
  uint32_t motorTrigger() const { return motorTrigger_; }
  bool previewActive() const { return preview_; }
  bool connected() const { return connected_; }
private:
  struct Entry { uint32_t id=0; std::array<uint8_t,20> command{}; Reply reply{}; };
  static uint32_t read32(const uint8_t* b) {
    return uint32_t(b[0]) | uint32_t(b[1])<<8 | uint32_t(b[2])<<16 | uint32_t(b[3])<<24;
  }
  static bool validPreview(const uint8_t* b) {
    // PREVIEW leaves configuration unchanged and ignores expectedConfigRevision.
    const uint32_t pattern=read32(b+10);
    return b[0]==1 && (b[1]==4 || b[1]==7) && pattern>=1 && pattern<=3 && read32(b+14)==0 && !b[18] && !b[19];
  }
  static Reply result(const uint8_t* command,uint8_t status) {
    Reply reply; reply.available=true; reply.bytes[0]=1; reply.bytes[1]=command[1];
    std::memcpy(reply.bytes.data()+2,command+2,4); reply.bytes[6]=status;
    // Clock and configuration fields stay zero until those features are integrated.
    return reply;
  }
  void clearSession() {
    connected_=preview_=motor_=false; highestID_=0; nextSlot_=0;
    for (auto& entry:cache_) entry=Entry{};
  }
  bool concurrentReceiver_=false,alarmAllowed_=true,alarm_=false;
  SetupAccess access_;
  bool motorReady_, phoneAlerts_=false, externalBusy_=false, priorityAlert_=false, connected_=false, preview_=false, motor_=false;
  Mode mode_=Mode::recovering;
  uint32_t setupStart_=0,lastCommand_=0,previewStart_=0,highestID_=0;
  uint32_t period_=300,pulseCycle_=0,motorTrigger_=0;
  size_t nextSlot_=0;
  std::array<Entry,8> cache_{};
};
}
