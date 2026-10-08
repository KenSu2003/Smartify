#include <Arduino.h>
#include <Adafruit_DRV2605.h>

namespace {
constexpr unsigned long kTestIntervalMs = 2000;
constexpr uint8_t kTestEffects[] = {1, 14, 47, 52, 73};
constexpr size_t kTestEffectCount = sizeof(kTestEffects) / sizeof(kTestEffects[0]);
// Allow the waveform library to use the full available drive voltage.
constexpr uint8_t kMaximumDriveClamp = 0xFF;

Adafruit_DRV2605 haptic;
unsigned long lastTestMs = 0;
size_t nextEffect = 0;
bool serialSessionActive = false;
}

void setup() {
  Serial.begin(115200);

  if (!haptic.begin()) {
    Serial.println("DRV2605L not found. Check 3V3, GND, SDA (A4), and SCL (A5).");
    while (true) {
      delay(1000);
    }
  }

  haptic.selectLibrary(1);
  haptic.writeRegister8(DRV2605_REG_CLAMPV, kMaximumDriveClamp);
  haptic.setMode(DRV2605_MODE_INTTRIG);
  Serial.println("Connect the serial monitor to start the vibration test.");
}

void loop() {
  if (!Serial) {
    if (serialSessionActive) {
      haptic.stop();
      serialSessionActive = false;
    }
    delay(10);
    return;
  }

  if (!serialSessionActive) {
    serialSessionActive = true;
    lastTestMs = millis() - kTestIntervalMs;
    Serial.println("DRV2605L vibration test started.");
  }

  const unsigned long now = millis();
  if (now - lastTestMs < kTestIntervalMs) {
    return;
  }

  lastTestMs = now;
  const uint8_t effect = kTestEffects[nextEffect];
  haptic.setWaveform(0, effect);
  haptic.setWaveform(1, 0);
  haptic.go();

  Serial.print("Playing DRV2605L effect ");
  Serial.println(effect);
  nextEffect = (nextEffect + 1) % kTestEffectCount;
}
