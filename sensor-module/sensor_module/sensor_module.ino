/*
 * Smartify sensor module
 * Board:  Arduino Nano 33 IoT
 * Sensors now: MAX4466 mic on A0, MLX90614 temp on I2C (A4/A5)
 *
 * Users configure events in kEvents[]: which sensor, what trips it,
 * and which bracelet vibration pattern to advertise (001 slow, 002 medium, 003 fast).
 *
 * Libraries: ArduinoBLE, Adafruit MLX90614 Library
 * Do NOT include WiFiNINA — it leaves NINA in WiFi mode and BLE.begin() fails.
 */

#include <math.h>
#include <Wire.h>
#include <Adafruit_MLX90614.h>
#include <ArduinoBLE.h>

// ---- Sensors ----
static const int PIN_MIC = A0;

enum SensorId : uint8_t {
  SENSOR_SOUND = 1,
  SENSOR_TEMP = 2,
};

enum TriggerId : uint8_t {
  TRIG_LOUD = 1,       // peak-to-peak amplitude >= threshold
  TRIG_TONE_3500 = 2,  // ~3500 Hz tone (SFM-27). threshold = minimum score_3500
  TRIG_TEMP_C = 3,     // MLX90614 object temperature >= threshold (°C)
};

// Bracelet haptic codes. 0 = idle.
static const uint8_t PATTERN_SLOW = 1;    // 600 ms
static const uint8_t PATTERN_MEDIUM = 2;  // 300 ms
static const uint8_t PATTERN_FAST = 3;    // 150 ms

struct EventRule {
  const char* purpose;
  SensorId sensor;
  TriggerId trigger;
  float threshold;
  uint8_t pattern;
  uint8_t priority;  // higher wins when more than one event is true
  bool enabled;
};

// ---- User configuration ----
// Change purpose, threshold, pattern, priority, or enabled.
// Add a row to map another use of the same sensors.
static EventRule kEvents[] = {
    {"fire alarm", SENSOR_SOUND, TRIG_TONE_3500, 50.0f, PATTERN_FAST, 30, true},
    {"high temperature", SENSOR_TEMP, TRIG_TEMP_C, 60.0f, PATTERN_MEDIUM, 20, true},
    {"loud sound", SENSOR_SOUND, TRIG_LOUD, 80.0f, PATTERN_SLOW, 10, true},
};
static const int kEventCount = sizeof(kEvents) / sizeof(kEvents[0]);

// ---- Sound detector (bench-tuned on this mic) ----
static const int AMP_SAMPLES = 64;
static const int TONE_SAMPLES = 512;
static const float PEAK_FREQ_MIN_HZ = 200.0f;
static const float PEAK_FREQ_MAX_HZ = 4500.0f;
static const float PEAK_FREQ_STEP_HZ = 100.0f;
static const float FIRE_TARGET_HZ = 3500.0f;
static const float FIRE_FREQ_MIN_HZ = 2800.0f;
static const float FIRE_FREQ_MAX_HZ = 4200.0f;
static const float FIRE_SCORE_HARD_MIN = 300.0f;  // score above this is a tone hit by itself
static const int FIRE_AMP_MIN = 40;
static const int TONE_HIT_FRAMES = 2;
static const float MIN_FS_FOR_TONE_HZ = 8000.0f;

// ---- Temp ----
static const unsigned long TEMP_SAMPLE_MS = 500;

// ---- Radio ----
static const unsigned long EVENT_HOLD_MS = 5000;
static const unsigned long BLE_STATUS_MS = 5000;

BLEService smartifyService("19b10000-e8f2-537e-4f6c-d104768a1214");
BLEUnsignedShortCharacteristic eventCodeChar(
    "19b10001-e8f2-537e-4f6c-d104768a1214", BLERead | BLENotify);

Adafruit_MLX90614 mlx = Adafruit_MLX90614();

static int toneBuf[TONE_SAMPLES];
static float gSampleRateHz = 0.0f;

struct Reading {
  int amplitude;
  float freqPeak;
  float score3500;
  bool fsOk;
  bool toneHit;
  float objectC;
  bool tempOk;
};

Reading reading = {};
int toneHitStreak = 0;
bool tempSensorOk = false;
unsigned long lastTempMs = 0;
unsigned long eventHoldUntilMs = 0;
int heldPattern = 0;
const char* heldPurpose = "";

char deviceUuid[9];
char bleName[28];
int lastBleCode = -1;
unsigned long lastBleStatusMs = 0;
bool bleOk = false;

void configureFastADC() {
#if defined(ARDUINO_ARCH_SAMD)
  analogReadResolution(10);
  ADC->CTRLA.bit.ENABLE = 0;
  while (ADC->STATUS.bit.SYNCBUSY) {
  }
  ADC->CTRLB.reg = (ADC->CTRLB.reg & ~ADC_CTRLB_PRESCALER_Msk) | ADC_CTRLB_PRESCALER_DIV16;
  ADC->SAMPCTRL.reg = 0x02;
  ADC->CTRLA.bit.ENABLE = 1;
  while (ADC->STATUS.bit.SYNCBUSY) {
  }
#else
  analogReadResolution(10);
#endif
}

void buildDeviceUuid() {
#if defined(ARDUINO_ARCH_SAMD)
  uint32_t id = *(volatile uint32_t*)0x0080A048;
  snprintf(deviceUuid, sizeof(deviceUuid), "%08lX", (unsigned long)id);
#else
  snprintf(deviceUuid, sizeof(deviceUuid), "00000001");
#endif
}

void startBleAdvertising() {
  BLE.stopAdvertise();
  BLE.setDeviceName(bleName);
  BLE.setLocalName(bleName);
  BLE.setAdvertisedService(smartifyService);
  BLE.advertise();
}

void setBleAdvertCode(int code) {
  if (!bleOk || code == lastBleCode) {
    return;
  }
  lastBleCode = code;
  snprintf(bleName, sizeof(bleName), "SMARTIFY-%s-%03d", deviceUuid, code);
  eventCodeChar.writeValue((uint16_t)code);
  startBleAdvertising();
  Serial.print(" | BLE ");
  Serial.print(bleName);
}

void setupBle() {
  buildDeviceUuid();
  snprintf(bleName, sizeof(bleName), "SMARTIFY-%s-000", deviceUuid);

  bleOk = false;
  for (int attempt = 1; attempt <= 5; attempt++) {
    delay(750);
    Serial.print("BLE.begin attempt ");
    Serial.print(attempt);
    Serial.print("... ");
    if (BLE.begin()) {
      Serial.println("OK");
      bleOk = true;
      break;
    }
    Serial.println("FAIL");
  }
  if (!bleOk) {
    Serial.println("ERROR: BLE failed. Direct USB power, NINA firmware >= 1.4.8, no WiFiNINA.");
    return;
  }

  BLE.setDeviceName(bleName);
  BLE.setLocalName(bleName);
  BLE.setAdvertisedService(smartifyService);
  smartifyService.addCharacteristic(eventCodeChar);
  BLE.addService(smartifyService);
  eventCodeChar.writeValue((uint16_t)0);
  lastBleCode = 0;
  startBleAdvertising();
  Serial.print("BLE name: ");
  Serial.println(bleName);
}

void captureToneBuffer() {
  unsigned long t0 = micros();
  for (int i = 0; i < TONE_SAMPLES; i++) {
    toneBuf[i] = analogRead(PIN_MIC);
  }
  unsigned long dt = micros() - t0;
  if (dt < 1) {
    dt = 1;
  }
  gSampleRateHz = (float)TONE_SAMPLES * 1000000.0f / (float)dt;
}

int readPeakToPeak(int numSamples) {
  int vmin = 1023;
  int vmax = 0;
  for (int i = 0; i < numSamples; i++) {
    int v = analogRead(PIN_MIC);
    if (v < vmin) vmin = v;
    if (v > vmax) vmax = v;
  }
  return vmax - vmin;
}

float goertzelMagnitudeAt(float targetFreqHz) {
  if (gSampleRateHz < 1.0f || targetFreqHz >= gSampleRateHz * 0.45f) {
    return 0.0f;
  }
  const float omega = 2.0f * PI * targetFreqHz / gSampleRateHz;
  const float coeff = 2.0f * cosf(omega);
  float s0 = 0.0f, s1 = 0.0f, s2 = 0.0f;
  const float mid = 512.0f;
  for (int i = 0; i < TONE_SAMPLES; i++) {
    float x = (float)toneBuf[i] - mid;
    s0 = x + coeff * s1 - s2;
    s2 = s1;
    s1 = s0;
  }
  const float real = s1 - s2 * cosf(omega);
  const float imag = s2 * sinf(omega);
  return sqrtf(real * real + imag * imag);
}

float bufferRms() {
  const float mid = 512.0f;
  double acc = 0.0;
  for (int i = 0; i < TONE_SAMPLES; i++) {
    float x = (float)toneBuf[i] - mid;
    acc += (double)x * (double)x;
  }
  return sqrtf((float)(acc / TONE_SAMPLES));
}

float estimateFreqPeakBin() {
  float bestFreq = 0.0f;
  float bestMag = -1.0f;
  float maxF = PEAK_FREQ_MAX_HZ;
  float nyq = gSampleRateHz * 0.45f;
  if (maxF > nyq) maxF = nyq;
  if (PEAK_FREQ_MIN_HZ >= maxF) return 0.0f;
  for (float f = PEAK_FREQ_MIN_HZ; f <= maxF + 0.1f; f += PEAK_FREQ_STEP_HZ) {
    float mag = goertzelMagnitudeAt(f);
    if (mag > bestMag) {
      bestMag = mag;
      bestFreq = f;
    }
  }
  return bestFreq;
}

void sampleSound() {
  reading.amplitude = readPeakToPeak(AMP_SAMPLES);
  captureToneBuffer();
  float rms = bufferRms();
  if (rms < 1.0f) rms = 1.0f;
  reading.freqPeak = estimateFreqPeakBin();
  reading.score3500 = goertzelMagnitudeAt(FIRE_TARGET_HZ) / rms;
  reading.fsOk = gSampleRateHz >= MIN_FS_FOR_TONE_HZ;

  bool peakInBand =
      reading.freqPeak >= FIRE_FREQ_MIN_HZ && reading.freqPeak <= FIRE_FREQ_MAX_HZ;
  bool hardScore = reading.score3500 > FIRE_SCORE_HARD_MIN;
  bool gated = peakInBand && reading.amplitude >= FIRE_AMP_MIN;
  bool toneFrame = reading.fsOk && (hardScore || gated);
  if (toneFrame) {
    toneHitStreak++;
  } else {
    toneHitStreak = 0;
  }
  reading.toneHit = toneHitStreak >= TONE_HIT_FRAMES;
}

void sampleTemp(unsigned long now) {
  if (!tempSensorOk || now - lastTempMs < TEMP_SAMPLE_MS) {
    return;
  }
  lastTempMs = now;
  float objectC = mlx.readObjectTempC();
  if (isnan(objectC)) {
    reading.tempOk = false;
    return;
  }
  reading.objectC = objectC;
  reading.tempOk = true;
}

bool ruleTriggered(const EventRule& rule) {
  switch (rule.trigger) {
    case TRIG_LOUD:
      return reading.amplitude >= (int)rule.threshold;
    case TRIG_TONE_3500:
      // threshold is the minimum score when the peak is in the 3500 Hz band.
      // score > 300 still counts, matching the acoustic bench.
      if (!reading.toneHit) return false;
      return reading.score3500 >= rule.threshold || reading.score3500 > FIRE_SCORE_HARD_MIN;
    case TRIG_TEMP_C:
      return tempSensorOk && reading.tempOk && reading.objectC >= rule.threshold;
    default:
      return false;
  }
}

// Pick the enabled event with the highest priority. Pattern 0 means nothing active.
void selectEvent(uint8_t* pattern, const char** purpose) {
  *pattern = 0;
  *purpose = "";
  int bestPriority = -1;
  for (int i = 0; i < kEventCount; i++) {
    const EventRule& rule = kEvents[i];
    if (!rule.enabled || rule.pattern == 0) continue;
    if (!ruleTriggered(rule)) continue;
    if ((int)rule.priority > bestPriority) {
      bestPriority = rule.priority;
      *pattern = rule.pattern;
      *purpose = rule.purpose;
    }
  }
}

void setup() {
  Serial.begin(115200);
  while (!Serial && millis() < 5000) {
  }
  Serial.println();
  Serial.println("=== sensor_module boot ===");

  setupBle();

  analogReference(AR_DEFAULT);
  configureFastADC();
  captureToneBuffer();
  Serial.print("Mic fs=");
  Serial.print(gSampleRateHz, 0);
  Serial.println(" Hz");

  Wire.begin();
  tempSensorOk = mlx.begin();
  Serial.println(tempSensorOk ? "MLX90614 OK" : "MLX90614 missing — temp events off");

  Serial.println("Events:");
  for (int i = 0; i < kEventCount; i++) {
    const EventRule& rule = kEvents[i];
    Serial.print("  ");
    Serial.print(rule.enabled ? "on  " : "off ");
    Serial.print(rule.purpose);
    Serial.print(" -> pattern ");
    Serial.print(rule.pattern);
    Serial.print(" priority ");
    Serial.println(rule.priority);
  }
}

void loop() {
  if (bleOk) BLE.poll();

  unsigned long now = millis();
  sampleSound();
  sampleTemp(now);

  uint8_t pattern = 0;
  const char* purpose = "";
  selectEvent(&pattern, &purpose);

  if (pattern != 0) {
    heldPattern = pattern;
    heldPurpose = purpose;
    eventHoldUntilMs = now + EVENT_HOLD_MS;
  } else if (now >= eventHoldUntilMs) {
    heldPattern = 0;
    heldPurpose = "";
  }

  Serial.print("amp: ");
  Serial.print(reading.amplitude);
  Serial.print(" | peak: ");
  Serial.print(reading.freqPeak, 0);
  Serial.print(" Hz | score_3500: ");
  Serial.print(reading.score3500, 1);
  if (reading.tempOk) {
    Serial.print(" | object: ");
    Serial.print(reading.objectC, 1);
    Serial.print(" C");
  }
  if (heldPattern != 0) {
    Serial.print(" | event: ");
    Serial.print(heldPurpose);
    Serial.print(" pattern ");
    Serial.print(heldPattern);
  }

  setBleAdvertCode(heldPattern);

  if (bleOk && now - lastBleStatusMs >= BLE_STATUS_MS) {
    lastBleStatusMs = now;
    Serial.print(" | BLE adv:");
    Serial.print(bleName);
  } else if (!bleOk && now - lastBleStatusMs >= BLE_STATUS_MS) {
    lastBleStatusMs = now;
    Serial.print(" | BLE FAIL");
  }

  Serial.println();
  delay(20);
}
