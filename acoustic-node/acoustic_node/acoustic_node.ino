/*
 * Acoustic node — steps 1 & 2
 * Board:  Arduino Nano 33 IoT
 * Mic:    MAX4466 electret amplifier (analog OUT)
 *
 * 1) Read microphone amplitude
 * 2) If loud enough, print "loud sound"
 *
 * Later (not in this sketch): fire-alarm tone filter, BLE.
 */

// MAX4466 OUT → A0 (change if needed)
static const int PIN_MIC = A0;

// How many samples per measurement window
static const int NUM_SAMPLES = 256;

// Peak-to-peak amplitude above this counts as "loud"
// Nano 33 IoT ADC is ~0..4095 (12-bit) when analogReadResolution(12).
// Start around 400–800 and tune with Serial numbers.
static const int LOUD_THRESHOLD = 500;

// Don't spam "loud sound" every loop — minimum gap between prints (ms)
static const unsigned long LOUD_COOLDOWN_MS = 300;

unsigned long lastLoudPrintMs = 0;

void setup() {
  Serial.begin(115200);
  while (!Serial && millis() < 3000) {
    // USB native Serial on Nano 33 IoT — wait briefly for monitor
  }

  analogReadResolution(12);  // 0..4095
  analogReference(AR_DEFAULT);

  Serial.println("=== acoustic_node boot ===");
  Serial.println("MAX4466 on A0 | printing amplitude; 'loud sound' when over threshold");
  Serial.print("LOUD_THRESHOLD=");
  Serial.println(LOUD_THRESHOLD);
}

int readPeakToPeak() {
  int vmin = 4095;
  int vmax = 0;

  for (int i = 0; i < NUM_SAMPLES; i++) {
    int v = analogRead(PIN_MIC);
    if (v < vmin) vmin = v;
    if (v > vmax) vmax = v;
  }
  return vmax - vmin;
}

void loop() {
  int amplitude = readPeakToPeak();

  Serial.print("amplitude: ");
  Serial.println(amplitude);

  if (amplitude >= LOUD_THRESHOLD) {
    unsigned long now = millis();
    if (now - lastLoudPrintMs >= LOUD_COOLDOWN_MS) {
      lastLoudPrintMs = now;
      Serial.println("loud sound");
    }
  }

  delay(50);
}
