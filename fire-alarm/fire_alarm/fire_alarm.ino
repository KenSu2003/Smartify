/*
 * Simple IR fire / heat alarm
 * Board:  ESP32-WROOM-32E
 * Sensor: MLX90614 (I2C infrared temperature)
 * Alarm:  SFM-27 buzzer (2-wire: VCC to GPIO, GND to GND)
 *
 * Library (Arduino Library Manager):
 *   "Adafruit MLX90614 Library"
 */

#include <Wire.h>
#include <Adafruit_MLX90614.h>

// ---- Pins (change if your wiring differs) ----
static const int PIN_SDA = 21;      // MLX90614 SDA
static const int PIN_SCL = 22;      // MLX90614 SCL
static const int PIN_BUZZER = 25;   // SFM-27 VCC; other wire to GND

// ---- Alarm tuning ----
static const float ALARM_TEMP_C = 60.0f;
static const unsigned long SAMPLE_MS = 500;
static const unsigned long BEEP_ON_MS = 200;
static const unsigned long BEEP_OFF_MS = 200;
static const unsigned long ERROR_PRINT_MS = 2000;
// Heat alarm: hold buzzer continuously ON so the SFM-27's ~3 kHz tone is steady
// (gated 200ms beeps confused acoustic frequency detection).

Adafruit_MLX90614 mlx = Adafruit_MLX90614();

bool sensorOk = false;
bool alarmActive = false;
unsigned long lastSampleMs = 0;
unsigned long lastBeepToggleMs = 0;
unsigned long lastErrorPrintMs = 0;
bool beepOn = false;

void setBuzzer(bool on) {
  digitalWrite(PIN_BUZZER, on ? HIGH : LOW);
}

void scanI2C() {
  Serial.println("I2C scan:");
  byte found = 0;
  for (byte addr = 1; addr < 127; addr++) {
    Wire.beginTransmission(addr);
    if (Wire.endTransmission() == 0) {
      Serial.print("  device at 0x");
      if (addr < 16) {
        Serial.print('0');
      }
      Serial.println(addr, HEX);
      found++;
    }
  }
  if (found == 0) {
    Serial.println("  (none — check 3.3V, GND, SDA=21, SCL=22)");
  }
}

void setup() {
  Serial.begin(115200);
  delay(1500);  // time to open Serial Monitor after reset

  Serial.println();
  Serial.println("=== fire_alarm boot ===");
  Serial.flush();

  pinMode(PIN_BUZZER, OUTPUT);
  setBuzzer(false);

  Serial.print("I2C SDA=");
  Serial.print(PIN_SDA);
  Serial.print(" SCL=");
  Serial.println(PIN_SCL);
  Serial.print("Buzzer GPIO=");
  Serial.println(PIN_BUZZER);

  Wire.begin(PIN_SDA, PIN_SCL);
  delay(50);
  scanI2C();

  sensorOk = mlx.begin();
  if (!sensorOk) {
    Serial.println("ERROR: MLX90614 not found.");
    Serial.println("Fix wiring, then press RESET. Will keep printing...");
  } else {
    Serial.println("MLX90614 OK.");
    Serial.print("Alarm threshold (object C): ");
    Serial.println(ALARM_TEMP_C);
    Serial.println("Fire alarm ready.");
  }
  Serial.flush();
}

void loop() {
  unsigned long now = millis();

  if (!sensorOk) {
    // Keep Serial alive so the monitor never looks "stuck"
    if (now - lastErrorPrintMs >= ERROR_PRINT_MS) {
      lastErrorPrintMs = now;
      Serial.println("Waiting for MLX90614... (still not found)");
      scanI2C();
      Serial.flush();
    }
    // Slow fault beep
    setBuzzer((now / 1000) % 2 == 0);
    return;
  }

  if (now - lastSampleMs >= SAMPLE_MS) {
    lastSampleMs = now;

    float ambientC = mlx.readAmbientTempC();
    float objectC = mlx.readObjectTempC();

    if (isnan(ambientC) || isnan(objectC)) {
      Serial.println("WARN: bad MLX90614 reading");
    } else {
      alarmActive = (objectC >= ALARM_TEMP_C);

      Serial.print("Ambient: ");
      Serial.print(ambientC, 1);
      Serial.print(" C | Object: ");
      Serial.print(objectC, 1);
      Serial.print(" C | Alarm: ");
      Serial.println(alarmActive ? "ON" : "off");
    }
    Serial.flush();
  }

  if (!alarmActive) {
    setBuzzer(false);
    beepOn = false;
    return;
  }

  // unsigned long interval = beepOn ? BEEP_ON_MS : BEEP_OFF_MS;
  // if (now - lastBeepToggleMs >= interval) {
  //   lastBeepToggleMs = now;
  //   beepOn = !beepOn;
  //   setBuzzer(beepOn);
  // }

  // Continuous ON while alarming — active SFM-27 emits its ~3 kHz resonant tone.
  setBuzzer(alarmActive);
}
