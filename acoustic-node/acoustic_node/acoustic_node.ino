/*
 * Acoustic node — steps 1, 2 & 3
 * Board:  Arduino Nano 33 IoT
 * Mic:    MAX4466 electret amplifier (analog OUT)
 *
 * 1) Read microphone amplitude
 * 2) If loud enough, print "loud sound"
 * 3) If loud + strong energy near ~3 kHz (SFM-27 / typical smoke piezo),
 *    print "fire alarm"
 *
 * Also prints estimated frequency (Hz):
 *   freq_zcr  = zero-crossing estimate
 *   freq_peak = strongest Goertzel bin in 2.2–3.8 kHz
 *
 * SFM-27 datasheet resonant freq ≈ 3000 ± 500 Hz.
 * Later: BLE.
 */

#include <math.h>

static const int PIN_MIC = A0;

// ---- Amplitude (step 2) ----
static const int AMP_SAMPLES = 128;
static const int LOUD_THRESHOLD = 500;
static const unsigned long LOUD_COOLDOWN_MS = 300;

// ---- Tone filter ~3 kHz (step 3) ----
static const int TONE_SAMPLES = 200;
static const float SAMPLE_RATE_HZ = 10000.0f;
static const float TARGET_FREQ_HZ = 3000.0f;  // SFM-27 center
static const float FIRE_TONE_SCORE_MIN = 8.0f;
static const unsigned long FIRE_COOLDOWN_MS = 500;

// Peak search band for freq_peak
static const float PEAK_FREQ_MIN_HZ = 2200.0f;
static const float PEAK_FREQ_MAX_HZ = 3800.0f;
static const float PEAK_FREQ_STEP_HZ = 100.0f;

static int toneBuf[TONE_SAMPLES];

unsigned long lastLoudPrintMs = 0;
unsigned long lastFirePrintMs = 0;

void setup() {
  Serial.begin(115200);
  while (!Serial && millis() < 3000) {
  }

  analogReadResolution(12);  // 0..4095
  analogReference(AR_DEFAULT);

  Serial.println("=== acoustic_node boot ===");
  Serial.println("MAX4466 on A0");
  Serial.println("loud sound = amplitude | fire alarm = loud + ~3 kHz band");
  Serial.println("freq_zcr / freq_peak are estimates (Hz), not lab-accurate");
  Serial.print("LOUD_THRESHOLD=");
  Serial.println(LOUD_THRESHOLD);
  Serial.print("TARGET_FREQ_HZ=");
  Serial.println(TARGET_FREQ_HZ);
  Serial.print("FIRE_TONE_SCORE_MIN=");
  Serial.println(FIRE_TONE_SCORE_MIN);
}

int readPeakToPeak(int numSamples) {
  int vmin = 4095;
  int vmax = 0;
  for (int i = 0; i < numSamples; i++) {
    int v = analogRead(PIN_MIC);
    if (v < vmin) vmin = v;
    if (v > vmax) vmax = v;
  }
  return vmax - vmin;
}

void captureToneBuffer() {
  const unsigned long periodUs = (unsigned long)(1000000.0f / SAMPLE_RATE_HZ);
  unsigned long next = micros();
  for (int i = 0; i < TONE_SAMPLES; i++) {
    while ((long)(micros() - next) < 0) {
    }
    toneBuf[i] = analogRead(PIN_MIC);
    next += periodUs;
  }
}

float goertzelMagnitudeAt(float targetFreqHz) {
  const float omega = 2.0f * PI * targetFreqHz / SAMPLE_RATE_HZ;
  const float coeff = 2.0f * cosf(omega);
  float s0 = 0.0f;
  float s1 = 0.0f;
  float s2 = 0.0f;

  for (int i = 0; i < TONE_SAMPLES; i++) {
    float x = (float)toneBuf[i] - 2048.0f;
    s0 = x + coeff * s1 - s2;
    s2 = s1;
    s1 = s0;
  }

  const float real = s1 - s2 * cosf(omega);
  const float imag = s2 * sinf(omega);
  return sqrtf(real * real + imag * imag);
}

float bufferRms() {
  double acc = 0.0;
  for (int i = 0; i < TONE_SAMPLES; i++) {
    float x = (float)toneBuf[i] - 2048.0f;
    acc += (double)x * (double)x;
  }
  return sqrtf((float)(acc / TONE_SAMPLES));
}

// Rough pitch from zero crossings (works best on strong clean tones).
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

  const float durationSec = (float)TONE_SAMPLES / SAMPLE_RATE_HZ;
  if (durationSec <= 0.0f) {
    return 0.0f;
  }
  // Each full cycle ≈ 2 zero crossings
  return (crossings * 0.5f) / durationSec;
}

// Frequency bin with largest Goertzel magnitude in the search band.
float estimateFreqPeakBin() {
  float bestFreq = TARGET_FREQ_HZ;
  float bestMag = -1.0f;
  for (float f = PEAK_FREQ_MIN_HZ; f <= PEAK_FREQ_MAX_HZ + 0.1f; f += PEAK_FREQ_STEP_HZ) {
    float mag = goertzelMagnitudeAt(f);
    if (mag > bestMag) {
      bestMag = mag;
      bestFreq = f;
    }
  }
  return bestFreq;
}

void loop() {
  int amplitude = readPeakToPeak(AMP_SAMPLES);

  Serial.print("amplitude: ");
  Serial.print(amplitude);

  bool loud = amplitude >= LOUD_THRESHOLD;

  if (loud) {
    captureToneBuffer();
    float mag = goertzelMagnitudeAt(TARGET_FREQ_HZ);
    float rms = bufferRms();
    if (rms < 1.0f) {
      rms = 1.0f;
    }
    float toneScore = mag / rms;
    float freqZcr = estimateFreqZeroCrossing();
    float freqPeak = estimateFreqPeakBin();

    Serial.print(" | tone_score: ");
    Serial.print(toneScore, 1);
    Serial.print(" | freq_zcr: ");
    Serial.print(freqZcr, 0);
    Serial.print(" Hz | freq_peak: ");
    Serial.print(freqPeak, 0);
    Serial.print(" Hz");

    unsigned long now = millis();

    if (now - lastLoudPrintMs >= LOUD_COOLDOWN_MS) {
      lastLoudPrintMs = now;
      Serial.print(" | loud sound");
    }

    // Fire alarm: strong 3 kHz score, and peak bin in SFM-27-ish band
    bool peakInBand =
        (freqPeak >= 2500.0f && freqPeak <= 3500.0f) ||
        (freqZcr >= 2500.0f && freqZcr <= 3500.0f);

    if (toneScore >= FIRE_TONE_SCORE_MIN && peakInBand &&
        now - lastFirePrintMs >= FIRE_COOLDOWN_MS) {
      lastFirePrintMs = now;
      Serial.print(" | fire alarm");
    }
  }

  Serial.println();
  delay(40);
}
