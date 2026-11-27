/*
 * Minimal ESP32 Serial + LED test
 * Upload this instead of fire_alarm to debug a blank Serial Monitor.
 *
 * Tools:
 *   Board: ESP32 Dev Module
 *   USB CDC On Boot: Disabled   <-- important
 *   Port: your /dev/cu.usbserial-...
 *   Serial Monitor: 115200
 *
 * After upload: open Serial Monitor, press EN.
 * You should see "hello" every second.
 * Many DevKits also blink the blue LED on GPIO 2.
 */

static const int LED_PIN = 2;  // onboard LED on many ESP32 DevKits; harmless if unused

void setup() {
  pinMode(LED_PIN, OUTPUT);
  Serial.begin(115200);
  delay(2000);
  Serial.println();
  Serial.println("hello from ESP32");
  Serial.println("if you see this, Serial works");
  Serial.flush();
}

void loop() {
  Serial.println("ping");
  Serial.flush();
  digitalWrite(LED_PIN, HIGH);
  delay(500);
  digitalWrite(LED_PIN, LOW);
  delay(500);
}
