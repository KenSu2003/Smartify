// Three-pattern test with NO button, to isolate the problem.
// Same driver setup and same effect (14) as motor_test.cpp.
// Plays pattern 1, 2, 3 for 4 s each, pauses 1.5 s, and repeats forever.
#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_DRV2605.h>

// Use the same value that worked in motor_test.cpp.
constexpr bool kMotorIsLRA = false;

constexpr uint8_t kPulseEffect = 14;  // Strong Buzz, 100%
constexpr unsigned long kPeriodsMs[] = {600, 300, 150};
constexpr unsigned long kPatternDurationMs = 4000;
constexpr unsigned long kPauseMs = 1500;

Adafruit_DRV2605 haptic;

void pulse(unsigned long periodMs) {
  haptic.setWaveform(0, kPulseEffect);
  haptic.setWaveform(1, 0);
  haptic.go();
  delay(periodMs / 2);   // on
  haptic.stop();
  delay(periodMs / 2);   // off
}

void setup() {
  Serial.begin(115200);
  delay(1500);
  Wire.begin();

  while (!haptic.begin()) {
    Serial.println("DRV2605L begin() failed. Check 3V3, GND, SDA (A4), SCL (A5).");
    delay(500);
  }
  Serial.println("DRV2605L init OK");

  if (kMotorIsLRA) {
    haptic.useLRA();
    haptic.selectLibrary(6);
  } else {
    haptic.useERM();
    haptic.selectLibrary(1);
  }
  haptic.setMode(DRV2605_MODE_INTTRIG);
}

void loop() {
  for (size_t p = 0; p < 3; p++) {
    Serial.print("Pattern ");
    Serial.print(p + 1);
    Serial.print(" (period ");
    Serial.print(kPeriodsMs[p]);
    Serial.println(" ms)");

    const unsigned long start = millis();
    while (millis() - start < kPatternDurationMs) {
      pulse(kPeriodsMs[p]);
    }
    haptic.stop();
    delay(kPauseMs);
  }
}