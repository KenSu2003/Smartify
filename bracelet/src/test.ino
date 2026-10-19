// Minimal DRV2605L motor test. Copy this over src/main.cpp and flash.
// No button needed: it buzzes once per second and prints what it does.
#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_DRV2605.h>

// Set to true if your motor is an LRA (linear resonant actuator, usually a
// flat/rectangular part). Leave false for an ERM (coin or cylinder motor).
constexpr bool kMotorIsLRA = false;

Adafruit_DRV2605 haptic;

void setup() {
  Serial.begin(115200);
  delay(1500);  // gives you time to open the serial monitor; does not block

  Wire.begin();

  // Quick I2C check: the DRV2605L should show up at address 0x5A.
  Wire.beginTransmission(0x5A);
  const uint8_t err = Wire.endTransmission();
  Serial.print("I2C 0x5A: ");
  Serial.println(err == 0 ? "found" : "NOT FOUND (check wiring)");

  while (!haptic.begin()) {
    Serial.println("DRV2605L begin() failed. Check 3V3, GND, SDA (A4), SCL (A5).");
    delay(500);
  }
  Serial.println("DRV2605L init OK");

  if (kMotorIsLRA) {
    haptic.useLRA();
    haptic.selectLibrary(6);   // LRA library
  } else {
    haptic.useERM();
    haptic.selectLibrary(1);   // ERM library
  }
  haptic.setMode(DRV2605_MODE_INTTRIG);
}

void loop() {
  Serial.println("Buzz (effect 14, strong buzz 100%)");
  haptic.setWaveform(0, 14);  // strong buzz
  haptic.setWaveform(1, 0);   // end of sequence
  haptic.go();
  delay(1000);
}