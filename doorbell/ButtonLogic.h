#pragma once
#include <stdint.h>

class ButtonLogic {
 public:
  // Read the starting state. A button held at power-up must not trigger.
  void begin(bool released, uint32_t now) {
    candidateReleased_ = stableReleased_ = released;
    changedAt_ = now;
    armed_ = false;
  }

  bool update(bool released, uint32_t now) {
    // Restart the wait whenever the electrical signal changes.
    if (released != candidateReleased_) {
      candidateReleased_ = released;
      changedAt_ = now;
    }
    // Accept a change only after 30 ms of steady input to ignore contact bounce.
    if (uint32_t(now - changedAt_) < 30) return false;
    // A press starts when the accepted state changes from released to pressed.
    const bool pressEdge = stableReleased_ && !candidateReleased_;
    stableReleased_ = candidateReleased_;
    if (stableReleased_) {
      // A steady release allows the next press to trigger.
      armed_ = true;
      return false;
    }
    if (pressEdge && armed_) {
      // Return true once; holding the button cannot create more events.
      armed_ = false;
      return true;
    }
    return false;
  }

  bool isPressed() const { return !stableReleased_; }

 private:
  // Latest reading, accepted reading, permission for another press, and time.
  bool candidateReleased_ = true;
  bool stableReleased_ = true;
  bool armed_ = false;
  uint32_t changedAt_ = 0;
};
