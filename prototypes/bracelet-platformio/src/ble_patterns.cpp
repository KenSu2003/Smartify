/*
 * Bracelet haptic receiver, controlled over Bluetooth LE.
 * Board:  Arduino Nano 33 IoT
 * Driver: DRV2605L haptic driver (I2C: SDA = A4, SCL = A5)
 *
 * The phone writes a code to the "code" characteristic:
 *   1 (001) -> pattern 1 (slow)    for 5 seconds
 *   2 (002) -> pattern 2 (medium)  for 5 seconds
 *   3 (003) -> pattern 3 (fast)    for 5 seconds
 *   0 (000) -> stop
 * Sending a new code while a pattern is running switches to it immediately
 * and restarts the 5 second timer.
 *
 * All patterns use the same effect (same intensity); only the pulse rate differs.
 * Nothing here waits for a USB serial connection, so it runs on battery.
 *
 * Libraries (platformio.ini lib_deps):
 *   arduino-libraries/ArduinoBLE
 *   adafruit/Adafruit DRV2605 Library
 * Do NOT include WiFiNINA: it leaves the NINA module in WiFi mode and
 * BLE.begin() then fails.
 */

#include <Arduino.h>
#include <ArduinoBLE.h>
#include <Adafruit_DRV2605.h>

namespace {
// ---------------- Haptic settings ----------------
// Use the same value that worked in motor_test.cpp.
// false = ERM (coin/cylinder motor), true = LRA (flat/rectangular motor).
constexpr bool kMotorIsLRA = false;

// Library effect used for every pulse: 14 = Strong Buzz, 100%.
constexpr uint8_t kPulseEffect = 14;
// Allow the driver to use the full available drive voltage.
constexpr uint8_t kMaximumDriveClamp = 0xFF;

// Pulse period per code (each pulse is on for the first half of the period).
//   Code 1: ~1.7 Hz   Code 2: ~3.3 Hz   Code 3: ~6.7 Hz
constexpr unsigned long kPatternPeriodsMs[] = {600, 300, 150};
constexpr int kPatternCount = sizeof(kPatternPeriodsMs) / sizeof(kPatternPeriodsMs[0]);
constexpr unsigned long kPatternDurationMs = 5000;

// ---------------- BLE settings ----------------
// Distinct from the fire-alarm node's UUIDs so a phone can tell them apart.
const char* kServiceUuid = "19b20000-e8f2-537e-4f6c-d104768a1214";
const char* kCodeCharUuid = "19b20001-e8f2-537e-4f6c-d104768a1214";

BLEService braceletService(kServiceUuid);
// Variable-length (up to 8 bytes) so the phone can write 1 byte, 2 bytes or text.
BLECharacteristic codeChar(kCodeCharUuid,
                           BLERead | BLEWrite | BLEWriteWithoutResponse, 8, false);

Adafruit_DRV2605 haptic;
char bleName[28];

// ---------------- State ----------------
volatile int pendingCode = -1;  // set by the BLE write handler, -1 = nothing
int activeCode = 0;             // 0 = off, 1..kPatternCount = running
unsigned long patternStartMs = 0;
unsigned long cycleStartMs = 0;
bool pulseActive = false;

// ---------------- Haptic helpers ----------------
void configureHaptic() {
  if (kMotorIsLRA) {
    haptic.useLRA();
    haptic.selectLibrary(6);  // LRA library
  } else {
    haptic.useERM();
    haptic.selectLibrary(1);  // ERM library
  }
  haptic.writeRegister8(DRV2605_REG_CLAMPV, kMaximumDriveClamp);
  haptic.setMode(DRV2605_MODE_INTTRIG);
}

void startPulse() {
  haptic.setWaveform(0, kPulseEffect);
  haptic.setWaveform(1, 0);
  haptic.go();
  pulseActive = true;
}

void stopPulse() {
  haptic.stop();
  pulseActive = false;
}

void blinkLed(int times, unsigned long onMs, unsigned long offMs) {
  for (int i = 0; i < times; i++) {
    digitalWrite(LED_BUILTIN, HIGH);
    delay(onMs);
    digitalWrite(LED_BUILTIN, LOW);
    delay(offMs);
  }
}

void startCode(int code) {
  if (code >= 1 && code <= kPatternCount) {
    activeCode = code;
    patternStartMs = millis();
    cycleStartMs = patternStartMs;
    startPulse();
    digitalWrite(LED_BUILTIN, HIGH);
    Serial.print("Code ");
    Serial.print(code);
    Serial.print(" -> pattern, period ");
    Serial.print(kPatternPeriodsMs[code - 1]);
    Serial.println(" ms, 5 s");
  } else {
    activeCode = 0;
    stopPulse();
    digitalWrite(LED_BUILTIN, LOW);
    if (code == 0) {
      Serial.println("Code 0 -> stop");
    } else {
      Serial.print("Ignored unknown code ");
      Serial.println(code);
    }
  }
}

void updatePattern() {
  if (activeCode == 0) return;

  const unsigned long now = millis();
  if (now - patternStartMs >= kPatternDurationMs) {
    Serial.println("Pattern finished");
    startCode(0);
    return;
  }

  const unsigned long period = kPatternPeriodsMs[activeCode - 1];
  if (now - cycleStartMs >= period) {
    cycleStartMs += period;  // steady rhythm without drift
    startPulse();
  } else if (pulseActive && (now - cycleStartMs) >= period / 2) {
    stopPulse();  // cut the buzz short so the off-time is silent
  }
}

// ---------------- BLE helpers ----------------
// Accepts: a single byte (0x01), two bytes little-endian (01 00), or ASCII
// text such as "1" or "001" (what a phone app sends when you type text).
int parseCode(const uint8_t* b, int n) {
  if (n <= 0) return -1;

  bool allDigits = true;
  for (int i = 0; i < n; i++) {
    if (b[i] < '0' || b[i] > '9') {
      allDigits = false;
      break;
    }
  }
  if (allDigits) {
    int v = 0;
    for (int i = 0; i < n; i++) v = v * 10 + (b[i] - '0');
    return v;
  }

  if (n == 1) return b[0];
  return b[0] | (b[1] << 8);
}

void onCodeWritten(BLEDevice central, BLECharacteristic characteristic) {
  uint8_t buf[8];
  int n = characteristic.readValue(buf, sizeof(buf));
  pendingCode = parseCode(buf, n);
}

void onDisconnected(BLEDevice central) {
  BLE.advertise();  // keep the bracelet discoverable after the phone leaves
}

void setupBle() {
  uint32_t id = *(volatile uint32_t*)0x0080A048;  // SAMD21 unique ID word
  snprintf(bleName, sizeof(bleName), "SMARTIFY-BR-%08lX", (unsigned long)id);

  // Give the NINA module time to boot after power-up, then retry until it
  // answers (never blocks on USB). Failure signal: 2 quick LED blinks.
  delay(750);
  while (!BLE.begin()) {
    Serial.println("BLE.begin failed, retrying...");
    BLE.end();
    blinkLed(2, 60, 100);
    delay(750);
  }

  BLE.setDeviceName(bleName);
  BLE.setLocalName(bleName);
  BLE.setAdvertisedService(braceletService);

  braceletService.addCharacteristic(codeChar);
  BLE.addService(braceletService);
  codeChar.writeValue((uint8_t)0);
  codeChar.setEventHandler(BLEWritten, onCodeWritten);
  BLE.setEventHandler(BLEDisconnected, onDisconnected);

  BLE.advertise();
  Serial.print("BLE advertising as: ");
  Serial.println(bleName);
  Serial.print("Service UUID: ");
  Serial.println(kServiceUuid);
}
}  // namespace

void setup() {
  // Starts the USB serial port but never waits for a host.
  Serial.begin(115200);
  pinMode(LED_BUILTIN, OUTPUT);

  // Boot indicator: 3 quick blinks = the program started (works on battery).
  blinkLed(3, 150, 150);
  delay(100);

  // Start BLE first, before other hardware work, so NINA init is clean.
  setupBle();

  // Retry until the driver answers instead of freezing on one failed attempt.
  // Failure signal: 1 quick LED blink.
  while (!haptic.begin()) {
    Serial.println("DRV2605L not found. Check 3V3, GND, SDA (A4), and SCL (A5).");
    blinkLed(1, 60, 60);
    delay(500);
  }
  configureHaptic();

  // Ready indicator: one short buzz.
  startPulse();
  delay(300);
  stopPulse();
  Serial.println("Ready. Write 1, 2 or 3 to the code characteristic (0 = stop).");
}

void loop() {
  BLE.poll();

  const int code = pendingCode;
  if (code != -1) {
    pendingCode = -1;
    startCode(code);
  }

  updatePattern();
}