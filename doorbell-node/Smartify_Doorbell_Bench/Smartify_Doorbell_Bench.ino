/* Smartify local bench demo. Board: Arduino Nano 33 IoT.
   See ../README.md for the tested button/LED wiring and integration limits.
   This sketch does not implement BLE or setup/pairing mode.
   Confirm the transistor, diode and load measurements before enabling D5.
*/
#include "ButtonLogic.h"

#ifndef ENABLE_BUZZER
#define ENABLE_BUZZER 0  // Enable only after driver/load and acoustic compatibility tests.
#endif

const uint8_t DOORBELL_PIN = 2;
const uint8_t SETUP_PIN = 4;
const uint8_t BUZZER_PIN = 5;
const uint8_t GREEN_PIN = 6;
const uint8_t RED_PIN = 7;
const uint8_t EVENT_TEST_PIN = 8;

ButtonLogic doorbell;
ButtonLogic setupButton;
uint32_t eventCount = 0;
uint32_t feedbackStartedAt = 0;
bool feedbackActive = false;

void setup() {
  // Latch LOW before selecting OUTPUT. The physical gate pull-down is still required.
  const uint8_t outputs[] = {BUZZER_PIN, GREEN_PIN, RED_PIN, EVENT_TEST_PIN};
  for (uint8_t pin : outputs) {
    digitalWrite(pin, LOW);
    pinMode(pin, OUTPUT);
  }
  // External 10k pull-ups to 3V3 are required on BOTH button inputs.
  pinMode(DOORBELL_PIN, INPUT);
  pinMode(SETUP_PIN, INPUT);
  Serial.begin(115200);
  const uint32_t now = millis();
  doorbell.begin(digitalRead(DOORBELL_PIN) == HIGH, now);
  setupButton.begin(digitalRead(SETUP_PIN) == HIGH, now);
}

void loop() {
  const uint32_t now = millis();
  if (doorbell.update(digitalRead(DOORBELL_PIN) == HIGH, now)) {
    ++eventCount;
    feedbackStartedAt = now;
    feedbackActive = true;
    if (Serial) {
      Serial.print("DOORBELL event=");
      Serial.println(eventCount);
    }
  }
  if (setupButton.update(digitalRead(SETUP_PIN) == HIGH, now) && Serial) {
    Serial.println("SETUP button test (pairing is not implemented)");
  }
  if (feedbackActive && uint32_t(now - feedbackStartedAt) >= 150) {
    feedbackActive = false;
  }
  digitalWrite(GREEN_PIN, feedbackActive ? HIGH : LOW);
  digitalWrite(RED_PIN, setupButton.isPressed() ? HIGH : LOW);
  digitalWrite(EVENT_TEST_PIN,
               feedbackActive && uint32_t(now - feedbackStartedAt) < 10 ? HIGH : LOW);
  digitalWrite(BUZZER_PIN, ENABLE_BUZZER && feedbackActive ? HIGH : LOW);
}
