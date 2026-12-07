#include <stdint.h>
#include <assert.h>
#include <stdio.h>
#define HIGH 1
#define LOW 0
#define INPUT 0
#define OUTPUT 1
static uint32_t fakeNow;
static int inputs[32];
static int outputs[32];
static int serialEvents;
void pinMode(uint8_t, int) {}
void digitalWrite(uint8_t p, int v) { outputs[p] = v; }
int digitalRead(uint8_t p) { return inputs[p]; }
uint32_t millis() { return fakeNow; }
struct SerialStub {
  void begin(int) {}
  operator bool() const { return true; }
  void print(const char*) {}
  void println(const char*) {}
  void println(uint32_t) { ++serialEvents; }
} Serial;
#include "../Smartify_Doorbell_Bench/Smartify_Doorbell_Bench.ino"
static void tick(uint32_t t) { fakeNow = t; loop(); }
int main() {
  inputs[2] = inputs[4] = HIGH;
  setup(); tick(30);
  inputs[2] = LOW; tick(100); tick(130);
  assert(eventCount == 1 && serialEvents == 1);
  assert(outputs[6] == HIGH && outputs[8] == HIGH);
  assert(outputs[5] == (ENABLE_BUZZER ? HIGH : LOW));
  tick(140); assert(outputs[8] == LOW && outputs[6] == HIGH);
  tick(280); assert(outputs[6] == LOW && outputs[5] == LOW);
  tick(10130); assert(eventCount == 1);
  inputs[2] = HIGH; tick(10200); tick(10230);
  inputs[2] = LOW; tick(10300); tick(10330);
  assert(eventCount == 2);
  inputs[4] = LOW; tick(10400); tick(10430); assert(outputs[7] == HIGH);
  inputs[4] = HIGH; tick(10500); tick(10530); assert(outputs[7] == LOW);
  assert(eventCount == 2);
  printf("PASS: actual sketch with ENABLE_BUZZER=%d; event count, outputs, timing, held input, setup test\n", ENABLE_BUZZER);
}
