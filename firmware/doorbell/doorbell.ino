#include "ButtonLogic.h"
#include <SensorBroadcast.h>
smartify::SensorBroadcast wireless;

// Set to 0 to test the buttons and LEDs without sound.
#ifndef ENABLE_BUZZER
#define ENABLE_BUZZER 1
#endif

// Arduino pin numbers; these match the existing wiring.
const uint8_t DOORBELL_PIN = 2;
const uint8_t MUTE_PIN = 4;
const uint8_t BUZZER_PIN = 5;
const uint8_t GREEN_PIN = 6;
const uint8_t RED_PIN = 7;
const uint8_t EVENT_TEST_PIN = 8;

// Each button tracks its own presses and releases.
ButtonLogic doorbell;
ButtonLogic muteButton;
// Remember the current event, chime start time, and sound setting.
uint32_t eventCount = 0;
uint32_t feedbackStartedAt = 0;
bool feedbackActive = false;
bool muted = false;
bool buzzerForEvent = false;

void setup() {
  // After power-up or reset, sound is enabled but nothing plays yet.
  muted = false;
  feedbackActive = false;
  buzzerForEvent = false;
  const uint8_t outputs[] = {BUZZER_PIN, GREEN_PIN, RED_PIN, EVENT_TEST_PIN};
  // Start every output off to avoid an unwanted beep or flash.
  for (uint8_t pin : outputs) {
    digitalWrite(pin, LOW);
    pinMode(pin, OUTPUT);
  }
  // Internal pull-ups make released buttons HIGH and pressed buttons LOW.
  pinMode(DOORBELL_PIN, INPUT_PULLUP);
  pinMode(MUTE_PIN, INPUT_PULLUP);
  Serial.begin(115200);
  wireless.begin(*(const volatile uint32_t*)0x0080A00C);
  const uint32_t now = millis();
  doorbell.begin(digitalRead(DOORBELL_PIN) == HIGH, now);
  muteButton.begin(digitalRead(MUTE_PIN) == HIGH, now);
}

void loop() {
  // Check time without delay(), so both buttons remain responsive.
  const uint32_t now = millis();
  wireless.poll(now);
  // One lower-button press toggles mute. Red stays on while muted.
  if (muteButton.update(digitalRead(MUTE_PIN) == HIGH, now)) {
    muted = !muted;
    // Stop the current sound; unmuting must not replay its remaining part.
    if (muted) buzzerForEvent = false;
    // Messages are optional; the buttons also work without Serial Monitor.
    if (Serial) Serial.println(muted ? "SOUND MUTED" : "SOUND ON");
  }
  // Count each new upper-button press, even when sound is muted.
  if (doorbell.update(digitalRead(DOORBELL_PIN) == HIGH, now)) {
    ++eventCount;
    // Muting changes sound only; every accepted press is offered to the radio.
    wireless.press(now);
    feedbackStartedAt = now;
    feedbackActive = true;
    buzzerForEvent = !muted;
    if (Serial) {
      Serial.print("DOORBELL event=");
      Serial.println(eventCount);
    }
  }
  // Subtracting times this way also handles the millis() clock wrapping.
  const uint32_t elapsed = uint32_t(now - feedbackStartedAt);
  if (feedbackActive && elapsed >= 640) {
    feedbackActive = false;
  }
  // Chime: sound 180 ms, pause 160 ms, sound 300 ms, then stop.
  const bool buzzerOn = feedbackActive && (elapsed < 180 || elapsed >= 340);
  // Green acknowledges the press for 150 ms, including muted presses.
  digitalWrite(GREEN_PIN, feedbackActive && elapsed < 150 ? HIGH : LOW);
  digitalWrite(RED_PIN, muted ? HIGH : LOW);
  // Optional measurement pulse on D8; no extra wire is needed for the demo.
  digitalWrite(EVENT_TEST_PIN,
               feedbackActive && elapsed < 10 ? HIGH : LOW);
  digitalWrite(BUZZER_PIN, ENABLE_BUZZER && !muted && buzzerForEvent && buzzerOn ? HIGH : LOW);
}
