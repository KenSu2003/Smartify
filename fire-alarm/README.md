# Simple fire / heat alarm

ESP32-WROOM-32E + MLX90614 (IR temperature) + SFM-27 (buzzer).

When the MLX90614 **object** temperature is at or above a threshold, the SFM-27 stays **on continuously** (steady ~3 kHz active-buzzer tone — easier for the acoustic node to detect).

## Hardware

| Part | Role |
|------|------|
| ESP32-WROOM-32E | MCU |
| MLX90614 | Non-contact IR temperature |
| SFM-27 | Buzzer / alarm |

## Wiring

### MLX90614 → ESP32 (3.3 V I2C)

| MLX90614 | ESP32 |
|----------|--------|
| VIN / VCC | **3.3 V** (not 5 V unless your module is 5 V tolerant and designed for it) |
| GND | GND |
| SDA | GPIO **21** |
| SCL | GPIO **22** |

### SFM-27 → ESP32

| SFM-27 | ESP32 |
|--------|--------|
| + | GPIO **25** |
| − | GND |

If the buzzer is too quiet or draws too much current, drive it with a transistor + resistor instead of a direct GPIO.

## Software

1. Install [Arduino IDE](https://www.arduino.cc/en/software) (or PlatformIO).
2. Add ESP32 board support.
3. Install library: **Adafruit MLX90614 Library** (Library Manager).
4. Open `fire_alarm/fire_alarm.ino`.
5. Select your ESP32 board / port and upload.

## Tuning

In `fire_alarm.ino`:

- `ALARM_TEMP_C` — trip point in °C (default `60.0`)
- `PIN_SDA` / `PIN_SCL` / `PIN_BUZZER` — change if your wiring differs

Open **Serial Monitor at 115200** to see ambient/object temps and alarm state.

## Notes

- This is a **heat / IR temperature demo**, not a certified smoke/fire detector.
- Point the MLX90614 at the surface you care about; distance and emissivity affect readings.
- Calibrate `ALARM_TEMP_C` with real tests before relying on it for anything serious.
