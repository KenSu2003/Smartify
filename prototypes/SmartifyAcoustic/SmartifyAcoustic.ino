/*
 * Acoustic detector with numbered household event broadcasts.
 * Board:  Arduino Nano 33 IoT
 * Mic:    MAX4466 electret amplifier (analog OUT → A0)
 * Radio: Smartify event packets; legacy name codes 001 fire / 003 sound.
 *
 * Faster ADC sampling + measured sample rate.
 * Warns when fs is too low to resolve ~3 kHz (SFM-27).
 *
 * Library (Arduino Library Manager):
 *   "ArduinoBLE"
 */

#include <math.h>
#include <SensorBroadcast.h>
smartify::SensorBroadcast wireless;
// Do NOT include WiFiNINA here: WiFi.firmwareVersion() / WiFi.begin() leave the
// NINA module in WiFi mode and BLE.begin() then fails.

static const int PIN_MIC = A0;

static const int AMP_SAMPLES = 64;
static const int LOUD_THRESHOLD = 80;  // amp gate only; tone score is the real fire cue
static const unsigned long LOUD_COOLDOWN_MS = 300;

static const int TONE_SAMPLES = 512;  // more samples once ADC is faster
static const float PEAK_FREQ_MIN_HZ = 200.0f;
static const float PEAK_FREQ_MAX_HZ = 4500.0f;
static const float PEAK_FREQ_STEP_HZ = 100.0f;

// Tuned from bench: SFM-27 shows freq_peak ≈ 3500 Hz, scores often 200–300.
static const float FIRE_TARGET_HZ = 3500.0f;
static const float FIRE_FREQ_MIN_HZ = 2800.0f;
static const float FIRE_FREQ_MAX_HZ = 4200.0f;
static const float FIRE_TONE_SCORE_MIN = 50.0f;  // SFM-27 bench ~200–300; ignore weak noise
static const float FIRE_SCORE_HARD_MIN = 300.0f; // score_3500 above this ⇒ fire regardless of peak/amp
static const int FIRE_AMP_MIN = 40;              // quiet frames (amp~11) are not the buzzer
static const unsigned long FIRE_COOLDOWN_MS = 400;
static const int FIRE_HIT_FRAMES_NEEDED = 2;

// Need fs > 2 * max tone. 8 kHz is a practical minimum for ~3.5 kHz.
static const float MIN_FS_FOR_FIRE_HZ = 8000.0f;

static int toneBuf[TONE_SAMPLES];
static float gSampleRateHz = 0.0f;

unsigned long lastLoudPrintMs = 0;
unsigned long lastFirePrintMs = 0;
int fireHitStreak = 0;

void configureFastADC() {
  // Nano 33 IoT = SAMD21. Speed up ADC clock / shorten sample time.
  // Safe no-ops if register layout differs slightly across core versions.
#if defined(ARDUINO_ARCH_SAMD)
  analogReadResolution(10);  // 0..1023 — faster than 12-bit

  ADC->CTRLA.bit.ENABLE = 0;
  while (ADC->STATUS.bit.SYNCBUSY) {
  }

  // Faster peripheral clock division
  ADC->CTRLB.reg = (ADC->CTRLB.reg & ~ADC_CTRLB_PRESCALER_Msk) | ADC_CTRLB_PRESCALER_DIV16;
  // Short sample length
  ADC->SAMPCTRL.reg = 0x02;

  ADC->CTRLA.bit.ENABLE = 1;
  while (ADC->STATUS.bit.SYNCBUSY) {
  }
#else
  analogReadResolution(10);
#endif
}

void setup() {
  Serial.begin(115200);

  Serial.println();
  Serial.println("=== acoustic_node boot ===");

  // BLE first — before heavy ADC work — so NINA init is clean.
  wireless.begin(*(const volatile uint32_t*)0x0080A00C);

  analogReference(AR_DEFAULT);
  configureFastADC();

  // Warm up + measure fs
  captureToneBuffer();

  Serial.println("MAX4466 on A0 | prints amp + frequencies every loop");
  Serial.print("Measured fs=");
  Serial.print(gSampleRateHz, 0);
  Serial.println(" Hz");
  if (gSampleRateHz < MIN_FS_FOR_FIRE_HZ) {
    Serial.println("WARNING: fs too low to reliably measure ~3.5 kHz (aliasing likely).");
  } else {
    Serial.println("fs OK for ~3.5 kHz detection.");
  }
  Serial.print("LOUD_THRESHOLD=");
  Serial.println(LOUD_THRESHOLD);
  Serial.print("FIRE target Hz=");
  Serial.print(FIRE_TARGET_HZ);
  Serial.print(" band=");
  Serial.print(FIRE_FREQ_MIN_HZ);
  Serial.print("..");
  Serial.println(FIRE_FREQ_MAX_HZ);
}

void captureToneBuffer() {
  unsigned long t0 = micros();
  for (int i = 0; i < TONE_SAMPLES; i++) {
    toneBuf[i] = analogRead(PIN_MIC);
  }
  unsigned long t1 = micros();
  unsigned long dt = t1 - t0;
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
  float s0 = 0.0f;
  float s1 = 0.0f;
  float s2 = 0.0f;
  const float mid = 512.0f;  // 10-bit mid-scale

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

float estimateFreqZeroCrossing() {
  long sum = 0;
  for (int i = 0; i < TONE_SAMPLES; i++) {
    sum += toneBuf[i];
  }
  const int mean = (int)(sum / TONE_SAMPLES);

  int crossings = 0;
  int prev = toneBuf[0] - mean;
  for (int i = 1; i < TONE_SAMPLES; i++) {
    int cur = toneBuf[i] - mean;
    if ((prev <= 0 && cur > 0) || (prev >= 0 && cur < 0)) {
      crossings++;
    }
    prev = cur;
  }

  const float durationSec = (float)TONE_SAMPLES / gSampleRateHz;
  if (durationSec <= 0.0f) {
    return 0.0f;
  }
  return (crossings * 0.5f) / durationSec;
}

float estimateFreqPeakBin() {
  float bestFreq = 0.0f;
  float bestMag = -1.0f;
  float maxF = PEAK_FREQ_MAX_HZ;
  float nyq = gSampleRateHz * 0.45f;
  if (maxF > nyq) {
    maxF = nyq;
  }
  float minF = PEAK_FREQ_MIN_HZ;
  if (minF >= maxF) {
    return 0.0f;
  }
  for (float f = minF; f <= maxF + 0.1f; f += PEAK_FREQ_STEP_HZ) {
    float mag = goertzelMagnitudeAt(f);
    if (mag > bestMag) {
      bestMag = mag;
      bestFreq = f;
    }
  }
  return bestFreq;
}

void loop() {
  wireless.poll(millis());

  int amplitude = readPeakToPeak(AMP_SAMPLES);
  captureToneBuffer();

  float rms = bufferRms();
  if (rms < 1.0f) {
    rms = 1.0f;
  }

  float freqZcr = estimateFreqZeroCrossing();
  float freqPeak = estimateFreqPeakBin();
  float magAtPeak = goertzelMagnitudeAt(freqPeak > 0 ? freqPeak : FIRE_TARGET_HZ);
  float toneScore = magAtPeak / rms;
  float scoreFire = goertzelMagnitudeAt(FIRE_TARGET_HZ) / rms;

  bool fsOk = gSampleRateHz >= MIN_FS_FOR_FIRE_HZ;

  Serial.print("amp: ");
  Serial.print(amplitude);
  Serial.print(" | fs: ");
  Serial.print(gSampleRateHz, 0);
  if (!fsOk) {
    Serial.print(" LOW!");
  }
  Serial.print(" | freq_zcr: ");
  Serial.print(freqZcr, 0);
  Serial.print(" Hz | freq_peak: ");
  Serial.print(freqPeak, 0);
  Serial.print(" Hz | tone_score: ");
  Serial.print(toneScore, 1);
  Serial.print(" | score_3500: ");
  Serial.print(scoreFire, 1);

  unsigned long now = millis();
  bool loud = amplitude >= LOUD_THRESHOLD;

  if (loud && now - lastLoudPrintMs >= LOUD_COOLDOWN_MS) {
    lastLoudPrintMs = now;
    Serial.print(" | loud sound");
  }

  // Fire when peak is in ~3.5 kHz band AND score_3500 is strong.
  // Or hard override: score_3500 > 300 alone counts as fire alarm.
  bool peakInFireBand =
      (freqPeak >= FIRE_FREQ_MIN_HZ && freqPeak <= FIRE_FREQ_MAX_HZ);
  bool strongFireTone = (scoreFire >= FIRE_TONE_SCORE_MIN);
  bool loudEnough = (amplitude >= FIRE_AMP_MIN);
  bool hardScore = (scoreFire > FIRE_SCORE_HARD_MIN);
  bool fireFrame =
      fsOk && (hardScore || (peakInFireBand && strongFireTone && loudEnough));

  if (fireFrame) {
    if (fireHitStreak < FIRE_HIT_FRAMES_NEEDED) fireHitStreak++;
  } else {
    fireHitStreak = 0;
  }

  bool fireAlarm = (fireHitStreak >= FIRE_HIT_FRAMES_NEEDED);
  if (fireAlarm) {
    if (now - lastFirePrintMs >= FIRE_COOLDOWN_MS) {
      lastFirePrintMs = now;
      Serial.print(" | fire alarm");
    }
  }

  wireless.sample(fireAlarm, loud, now);

  Serial.println();
  delay(20);
}
