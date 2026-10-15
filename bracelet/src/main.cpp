#include <Arduino.h>
#include <Adafruit_DRV2605.h>

namespace {
// Wire a push button between this pin and GND (internal pull-up is used).
constexpr uint8_t kButtonPin = 2;
constexpr unsigned long kDebounceMs = 30;

constexpr uint8_t kTestEffects[] = {1, 14, 47, 52, 73};
constexpr size_t kTestEffectCount = sizeof(kTestEffects) / sizeof(kTestEffects[0]);
// Allow the waveform library to use the full available drive voltage.
constexpr uint8_t kMaximumDriveClamp = 0xFF;
// Time to let the DRV2605L power up before talking to it on a cold boot.
constexpr unsigned long kPowerUpDelayMs = 100;
constexpr unsigned long kInitRetryDelayMs = 250;

Adafruit_DRV2605 haptic;
size_t nextEffect = 0;

// Debounce state
bool lastReading = HIGH;
bool stableState = HIGH;
unsigned long lastChangeMs = 0;

void configureHaptic() {
  haptic.selectLibrary(1);
  haptic.writeRegister8(DRV2605_REG_CLAMPV, kMaximumDriveClamp);
  haptic.setMode(DRV2605_MODE_INTTRIG);
}

void playNextEffect() {
  const uint8_t effect = kTestEffects[nextEffect];
  haptic.setWaveform(0, effect);
  haptic.setWaveform(1, 0);
  haptic.go();

  // Printing is harmless with no USB host; the output is simply dropped.
  Serial.print("Playing DRV2605L effect ");
  Serial.println(effect);
  nextEffect = (nextEffect + 1) % kTestEffectCount;
}
}  // namespace

void setup() {
  // Starts the USB serial port but never waits for a host.
  Serial.begin(115200);
  pinMode(kButtonPin, INPUT_PULLUP);

  // Let the driver and I2C bus settle after a cold power-up.
  delay(kPowerUpDelayMs);

  // Retry until the DRV2605L answers instead of freezing on one failed attempt.
  while (!haptic.begin()) {
    Serial.println("DRV2605L not found. Check 3V3, GND, SDA (A4), and SCL (A5).");
    delay(kInitRetryDelayMs);
  }

  configureHaptic();
  Serial.println("Ready. Press the button to play a vibration effect.");
}

void loop() {
  const bool reading = digitalRead(kButtonPin);
  const unsigned long now = millis();

  if (reading != lastReading) {
    lastChangeMs = now;
    lastReading = reading;
  }

  if ((now - lastChangeMs) > kDebounceMs && reading != stableState) {
    stableState = reading;
    if (stableState == LOW) {  // button pressed (pulled to GND)
      playNextEffect();
    }
  }
}