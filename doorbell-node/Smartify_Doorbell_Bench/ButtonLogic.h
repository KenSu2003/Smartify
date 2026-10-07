#pragma once
#include <stdint.h>

class ButtonLogic {
 public:
  void begin(bool released, uint32_t now) {
    candidateReleased_ = stableReleased_ = released;
    changedAt_ = now;
    armed_ = false;
  }

  bool update(bool released, uint32_t now) {
    if (released != candidateReleased_) {
      candidateReleased_ = released;
      changedAt_ = now;
    }
    if (uint32_t(now - changedAt_) < 30) return false;
    const bool pressEdge = stableReleased_ && !candidateReleased_;
    stableReleased_ = candidateReleased_;
    if (stableReleased_) {
      armed_ = true;
      return false;
    }
    if (pressEdge && armed_) {
      armed_ = false;
      return true;
    }
    return false;
  }

  bool isPressed() const { return !stableReleased_; }

 private:
  bool candidateReleased_ = true;
  bool stableReleased_ = true;
  bool armed_ = false;
  uint32_t changedAt_ = 0;
};
