#include "../doorbell.ino"
#include "../../bracelet/HouseholdAlerts.h"

SerialPort Serial;
TestRadio BLE;
TestController HCI;
uint32_t now = 0;
bool released = false;
int led = LOW, buzzer = LOW;
uint32_t millis() { return now; }
void pinMode(uint8_t pin, int mode) {
  assert((pin == 2 && mode == INPUT_PULLUP) || ((pin == 5 || pin == 6) && mode == OUTPUT));
}
int digitalRead(uint8_t pin) { assert(pin == 2); return released ? HIGH : LOW; }
void digitalWrite(uint8_t pin, int level) {
  assert(pin == 5 || pin == 6);
  (pin == 5 ? buzzer : led) = level;
}
void advance(uint32_t time, bool ringReleased) {
  now = time;
  released = ringReleased;
  loop();
}
smartify::SensorPacket broadcast() {
  const auto& bytes = BLE.advertisement.payload;
  smartify::SensorPacket packet{};
  assert(smartify::SensorPacket::decode(bytes.data(), bytes.size(), packet));
  return packet;
}
int main() {
  beginDoorbell(42);
  advance(100, false); // held at boot
  assert(broadcast().kind == 0);
  advance(101, true); advance(131, true);
  advance(200, false); advance(205, true); advance(210, false);
  advance(239, false);
  assert(broadcast().id == 0 && led == LOW && buzzer == LOW);
  advance(240, false);
  assert(broadcast().id == 1 && broadcast().kind == 1 && led == HIGH && buzzer == HIGH);
  smartify::EventJournal history;
  smartify::HouseholdAlerts bracelet(history);
  assert(bracelet.receive(broadcast(), now, true));
  for (uint32_t elapsed = 0; elapsed <= 5000; ++elapsed) {
    advance(240 + elapsed, false);
    if (elapsed < 5000) assert(!bracelet.receive(broadcast(), now, true));
    bracelet.tick(now);
    bool wristOn = elapsed < 250 || (elapsed >= 600 && elapsed < 850) ||
                   (elapsed >= 2500 && elapsed < 2750) || (elapsed >= 3100 && elapsed < 3350);
    assert(bracelet.motorOn() == wristOn);
    assert(led == (elapsed < 150));
    assert(buzzer == (elapsed < 180 || (elapsed >= 340 && elapsed < 640)));
  }
  assert(broadcast().kind == 0 && !bracelet.active() && eventCount == 1);
  advance(5300, true); advance(5330, true);
  advance(5400, false); advance(5430, false);
  assert(broadcast().id == 2 && bracelet.receive(broadcast(), now, true));
  puts("PASS: one ring, numbered broadcasts, local chime and two wrist pulse pairs");
}
