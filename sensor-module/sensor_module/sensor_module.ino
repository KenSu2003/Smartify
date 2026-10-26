/*
 * Smartify sensor module
 * Board: Arduino Nano 33 IoT
 *
 * What it does
 *   1. Read the mic (sound) and, if present, the IR temperature sensor.
 *   2. Compare those readings to the event rows in kEvents[].
 *   3. Advertise the winning row's bracelet vibration code over BLE.
 *
 * Read the file in this order
 *   kEvents[]        the table you edit (purpose, sensor, pattern)
 *   sampleSound()    turn the mic into amplitude + a 3500 Hz score
 *   sampleTemp()     turn the MLX90614 into an object temperature
 *   ruleTriggered()  does one row match the latest readings?
 *   selectEvent()    if several rows match, highest priority wins
 *   loop()           sample, pick a pattern, advertise it
 *
 * Advertised name: SMARTIFY-<board id>-<code>
 *   000 idle    001 slow    002 medium    003 fast
 *
 * Libraries: ArduinoBLE, Adafruit MLX90614
 * Do not include WiFiNINA. It puts the radio in Wi-Fi mode and BLE.begin() fails.
 */

#include <math.h>
#include <Wire.h>
#include <Adafruit_MLX90614.h>
#include <ArduinoBLE.h>

// =============================================================================
// 1. Event table  —  this is the part you configure
// =============================================================================

static const int PIN_MIC = A0;  // MAX4466 analog OUT

// Which physical sensor a row uses.
enum SensorId : uint8_t {
  SENSOR_SOUND = 1,
  SENSOR_TEMP = 2,
};

// How that sensor trips the row.
enum TriggerId : uint8_t {
  TRIG_LOUD = 1,       // mic peak-to-peak amplitude >= threshold
  TRIG_TONE_3500 = 2,  // energy near 3500 Hz; threshold is the minimum score
  TRIG_TEMP_C = 3,     // MLX90614 object temperature >= threshold, in °C
};

// Codes the bracelet already understands. 0 means "nothing happening".
static const uint8_t PATTERN_SLOW = 1;    // buzz every 600 ms
static const uint8_t PATTERN_MEDIUM = 2;  // buzz every 300 ms
static const uint8_t PATTERN_FAST = 3;    // buzz every 150 ms

// One row = one purpose. Example: "fire alarm" uses the mic tone and pattern 3.
struct EventRule {
  const char* purpose;  // label printed on Serial, e.g. "fire alarm"
  SensorId sensor;      // SOUND or TEMP
  TriggerId trigger;    // LOUD, TONE_3500, or TEMP_C
  float threshold;      // amplitude, tone score, or degrees C
  uint8_t pattern;      // 1 slow, 2 medium, 3 fast
  uint8_t priority;     // if two rows are true, the larger number wins
  bool enabled;         // false = ignore this row
};

// Edit these rows. Add another {...} line to define a new purpose.
static EventRule kEvents[] = {
    {"fire alarm", SENSOR_SOUND, TRIG_TONE_3500, 50.0f, PATTERN_FAST, 30, true},
    {"high temperature", SENSOR_TEMP, TRIG_TEMP_C, 60.0f, PATTERN_MEDIUM, 20, true},
    {"loud sound", SENSOR_SOUND, TRIG_LOUD, 80.0f, PATTERN_SLOW, 10, true},
};
static const int kEventCount = sizeof(kEvents) / sizeof(kEvents[0]);

// =============================================================================
// 2. Detector settings  —  how the sensors are measured, not what they mean
// =============================================================================

// Sound. Tuned on the bench: an SFM-27 buzzer shows up near 3500 Hz.
static const int AMP_SAMPLES = 64;            // short burst for loudness
static const int TONE_SAMPLES = 512;          // longer burst for frequency
static const float PEAK_FREQ_MIN_HZ = 200.0f;
static const float PEAK_FREQ_MAX_HZ = 4500.0f;
static const float PEAK_FREQ_STEP_HZ = 100.0f;
static const float FIRE_TARGET_HZ = 3500.0f;  // frequency we score for the tone event
static const float FIRE_FREQ_MIN_HZ = 2800.0f;
static const float FIRE_FREQ_MAX_HZ = 4200.0f;
static const float FIRE_SCORE_HARD_MIN = 300.0f;  // score above this is a tone by itself
static const int FIRE_AMP_MIN = 40;               // ignore a "tone" that is almost silent
static const int TONE_HIT_FRAMES = 2;             // require 2 loops in a row
static const float MIN_FS_FOR_TONE_HZ = 8000.0f;  // ADC must be fast enough for 3500 Hz

// Temperature. The MLX90614 is slow, so we do not read it every loop.
static const unsigned long TEMP_SAMPLE_MS = 500;

// Radio. Keep the last pattern on the air briefly after the sensor goes quiet.
static const unsigned long EVENT_HOLD_MS = 5000;
static const unsigned long BLE_STATUS_MS = 5000;

// =============================================================================
// 3. Live state  —  latest readings and the pattern currently on the air
// =============================================================================

// Phone scanners look for this service. The characteristic value is the pattern code.
BLEService smartifyService("19b10000-e8f2-537e-4f6c-d104768a1214");
BLEUnsignedShortCharacteristic eventCodeChar(
    "19b10001-e8f2-537e-4f6c-d104768a1214", BLERead | BLENotify);

Adafruit_MLX90614 mlx = Adafruit_MLX90614();

static int toneBuf[TONE_SAMPLES];  // one mic capture, reused by the frequency math
static float gSampleRateHz = 0.0f; // measured samples per second for that capture

// Numbers filled in by sampleSound() and sampleTemp(), then read by the event rows.
struct Reading {
  int amplitude;     // how loud, peak-to-peak
  float freqPeak;    // strongest frequency we searched, in Hz
  float score3500;   // how strong 3500 Hz is compared with the rest of the sound
  bool fsOk;         // true when the ADC is fast enough to trust freqPeak
  bool toneHit;      // true after TONE_HIT_FRAMES of a 3500 Hz-like sound
  float objectC;     // MLX90614 object temperature
  bool tempOk;       // true when objectC is a fresh valid reading
};

Reading reading = {};
int toneHitStreak = 0;
bool tempSensorOk = false;          // false if the MLX90614 was missing at boot
unsigned long lastTempMs = 0;
unsigned long eventHoldUntilMs = 0; // keep advertising until this time
int heldPattern = 0;                // 0, 1, 2, or 3
const char* heldPurpose = "";

char deviceUuid[9];   // 8 hex characters from the chip, plus a NUL
char bleName[28];     // "SMARTIFY-XXXXXXXX-003"
int lastBleCode = -1; // last code we actually put on the air; -1 = not yet
unsigned long lastBleStatusMs = 0;
bool bleOk = false;

// =============================================================================
// 4. BLE  —  put SMARTIFY-<id>-<pattern> on the air
// =============================================================================

// Nano 33 IoT ADC is too slow at the default settings to see a 3500 Hz tone.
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

// Stable id so two modules do not advertise the same name.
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

// Change the advertised code only when it actually changes.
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

// =============================================================================
// 5. Sound math
//    amplitude = how loud
//    freqPeak  = which frequency is strongest
//    score3500 = how much of the sound is the 3500 Hz buzzer tone
// =============================================================================

// Fill toneBuf[] and record how fast those samples were taken.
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

// Loudness: difference between the highest and lowest sample in a short burst.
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

// Strength of one frequency inside toneBuf[]. This is the Goertzel algorithm.
float goertzelMagnitudeAt(float targetFreqHz) {
  if (gSampleRateHz < 1.0f || targetFreqHz >= gSampleRateHz * 0.45f) {
    return 0.0f;
  }
  const float omega = 2.0f * PI * targetFreqHz / gSampleRateHz;
  const float coeff = 2.0f * cosf(omega);
  float s0 = 0.0f, s1 = 0.0f, s2 = 0.0f;
  const float mid = 512.0f;  // middle of a 10-bit ADC reading (0..1023)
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

// Overall energy in the capture. Used so a loud noise does not look like a tone.
float bufferRms() {
  const float mid = 512.0f;
  double acc = 0.0;
  for (int i = 0; i < TONE_SAMPLES; i++) {
    float x = (float)toneBuf[i] - mid;
    acc += (double)x * (double)x;
  }
  return sqrtf((float)(acc / TONE_SAMPLES));
}

// Try frequencies from 200 to 4500 Hz and return the strongest one.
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

// One mic pass. Writes amplitude, freqPeak, score3500, and toneHit into `reading`.
void sampleSound() {
  reading.amplitude = readPeakToPeak(AMP_SAMPLES);
  captureToneBuffer();

  float rms = bufferRms();
  if (rms < 1.0f) rms = 1.0f;  // avoid dividing by zero in a silent room

  reading.freqPeak = estimateFreqPeakBin();
  reading.score3500 = goertzelMagnitudeAt(FIRE_TARGET_HZ) / rms;
  reading.fsOk = gSampleRateHz >= MIN_FS_FOR_TONE_HZ;

  // A tone frame is either a very high 3500 Hz score, or a peak inside
  // 2800–4200 Hz that is also loud enough to be a real buzzer.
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

// =============================================================================
// 6. Temperature
// =============================================================================

// Keep the previous objectC between samples. A bad read clears tempOk.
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

// =============================================================================
// 7. Match the event table against the latest readings
// =============================================================================

// True when this one row's sensor condition is met right now.
bool ruleTriggered(const EventRule& rule) {
  switch (rule.trigger) {
    case TRIG_LOUD:
      return reading.amplitude >= (int)rule.threshold;
    case TRIG_TONE_3500:
      // toneHit already required two good frames. The row's threshold is the
      // minimum score_3500. A score above 300 also counts.
      if (!reading.toneHit) return false;
      return reading.score3500 >= rule.threshold || reading.score3500 > FIRE_SCORE_HARD_MIN;
    case TRIG_TEMP_C:
      return tempSensorOk && reading.tempOk && reading.objectC >= rule.threshold;
    default:
      return false;
  }
}

// Walk kEvents[]. Pattern 0 means no row is active.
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

// =============================================================================
// 8. Arduino setup and loop
// =============================================================================

void setup() {
  Serial.begin(115200);
  while (!Serial && millis() < 5000) {
  }
  Serial.println();
  Serial.println("=== sensor_module boot ===");

  // Radio first, before the fast-ADC changes, so the NINA module can start.
  setupBle();

  analogReference(AR_DEFAULT);
  configureFastADC();
  captureToneBuffer();  // one throwaway capture so the first printed fs is real
  Serial.print("Mic fs=");
  Serial.print(gSampleRateHz, 0);
  Serial.println(" Hz");

  Wire.begin();  // MLX90614 on the default Nano I2C pins, A4 and A5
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

  // --- read both sensors ---
  unsigned long now = millis();
  sampleSound();
  sampleTemp(now);

  // --- pick the winning event, and hold it on the air for EVENT_HOLD_MS ---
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

  // --- Serial: one line per loop so you can see why a pattern was chosen ---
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
