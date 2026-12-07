#include "ButtonLogic.h"
#include <SensorBroadcast.h>

#ifndef ENABLE_BUZZER
#define ENABLE_BUZZER 1
#endif

const uint8_t DOORBELL_PIN = 2;
const uint8_t BUZZER_PIN = 5;
const uint8_t GREEN_PIN = 6;

smartify::SensorBroadcast wireless;
ButtonLogic doorbell;
uint32_t eventCount = 0;
uint32_t feedbackStartedAt = 0;
bool feedbackActive = false;

void beginDoorbell(uint32_t source) {
  for (uint8_t pin : {BUZZER_PIN, GREEN_PIN}) {
    digitalWrite(pin, LOW);
    pinMode(pin, OUTPUT);
  }
  pinMode(DOORBELL_PIN, INPUT_PULLUP);
  Serial.begin(115200);
  wireless.begin(source);
  doorbell.begin(digitalRead(DOORBELL_PIN) == HIGH, millis());
}

void setup() {
  // This word of the SAMD21 serial number identifies the transmitter.
  beginDoorbell(*reinterpret_cast<const volatile uint32_t*>(0x0080A00C));
}

void loop() {
  const uint32_t now = millis();
  wireless.poll(now);
  if (doorbell.update(digitalRead(DOORBELL_PIN) == HIGH, now)) {
    wireless.press(now);
    feedbackStartedAt = now;
    feedbackActive = true;
    ++eventCount;
    if (Serial) {
      Serial.print("DOORBELL event=");
      Serial.println(eventCount);
    }
  }
  const uint32_t elapsed = now - feedbackStartedAt;
  if (elapsed >= 640) feedbackActive = false;
  digitalWrite(GREEN_PIN, feedbackActive && elapsed < 150 ? HIGH : LOW);
  const bool chime = feedbackActive && (elapsed < 180 || elapsed >= 340);
  digitalWrite(BUZZER_PIN, ENABLE_BUZZER && chime ? HIGH : LOW);
}
