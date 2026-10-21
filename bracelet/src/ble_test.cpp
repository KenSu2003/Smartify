#include <Arduino.h>
#include <WiFiNINA.h>

void setup() {
  Serial.begin(115200);
  delay(3000);

  Serial.println("Checking NINA firmware...");

  String version = WiFi.firmwareVersion();

  Serial.print("NINA firmware version: ");
  Serial.println(version);
}

void loop() {
}