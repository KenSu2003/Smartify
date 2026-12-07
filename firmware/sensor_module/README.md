# Sensor module

One Smartify module with more than one sensor. This version has **sound** (MAX4466) and **temperature** (MLX90614).

You configure what each reading means. Each row is an **event**: a purpose, which sensor trips it, and which **bracelet vibration pattern** to send.

The bracelet patterns are the same codes the bracelet already plays:

| Code | Pattern | Pulse period |
|------|---------|--------------|
| `000` | idle / stop | — |
| `001` | slow | 600 ms |
| `002` | medium | 300 ms |
| `003` | fast | 150 ms |

When an event is true, the module advertises `SMARTIFY-<uuid>-<code>` with that pattern code. A higher `priority` wins if several events are true at once. The code stays up for a few seconds (`EVENT_HOLD_MS`) so a short detection is still visible.

## Default events

Edit `kEvents[]` in `sensor_module.ino`.

| Purpose | Sensor | Trigger | Threshold | Pattern |
|---------|--------|---------|-----------|---------|
| fire alarm | sound | ~3500 Hz tone | score 50 (or score > 300) | fast `003` |
| high temperature | temp | object °C | 60 °C | medium `002` |
| loud sound | sound | peak-to-peak amp | 80 | slow `001` |

Set `enabled` to `false` to turn an event off. Change `purpose`, `threshold`, `pattern`, or `priority` for a different use (doorbell, kettle, alarm) without rewriting the detectors.

## Board

Arduino **Nano 33 IoT**. Both sensors are 3.3 V.

| Part | Nano 33 IoT |
|------|-------------|
| MAX4466 VCC / GND / OUT | **3.3 V** / GND / **A0** |
| MLX90614 VIN / GND | **3.3 V** / GND |
| MLX90614 SDA / SCL | **A4** / **A5** |

If the MLX90614 is not connected, temperature events stay off and sound still runs.

## Upload

Library Manager: **ArduinoBLE**, **Adafruit MLX90614 Library**. Run these from the repository root:

```bash
arduino-cli compile --fqbn arduino:samd:nano_33_iot firmware/sensor_module
arduino-cli upload -p /dev/cu.usbmodem* --fqbn arduino:samd:nano_33_iot firmware/sensor_module
```

Serial Monitor **115200**. Do not include WiFiNINA in this sketch; it leaves the NINA radio in Wi-Fi mode and `BLE.begin()` fails.

## Later

Phone-side editing of `kEvents[]` (purpose, threshold, pattern) over BLE. This sketch is the on-device table that editing will write.
