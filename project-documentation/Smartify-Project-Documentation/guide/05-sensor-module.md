# Sensor module

Branch `sensor_module`, commit `ecfcbdea3a73145b4c22440e2e9148d69a4cdb18`.

One Nano 33 IoT reads a microphone and an optional infrared thermometer, compares the readings with a table, and advertises the winning bracelet pattern. Wiring is in [Hardware and wiring](03-hardware-and-wiring.md). The radio format is in [Radio protocols](08-protocols.md).

## Files

| File | Use |
|---|---|
| `source/sensor_module/src/sensor_module/sensor_module.ino` | Firmware. Edit `kEvents[]` here |
| `source/sensor_module/src/README.md` | Branch README with the same table |
| `source/sensor_module/schematics/sensor_module/` | KiCad schematic and board |

## Event table

Each row is one purpose. `enabled: false` removes that row without deleting it. A larger `priority` wins when several rows match. Pattern 0 is ignored.

```cpp
{"fire alarm",       SENSOR_SOUND, TRIG_TONE_3500, 50.0f, PATTERN_FAST,   30, true},
{"high temperature", SENSOR_TEMP,  TRIG_TEMP_C,    60.0f, PATTERN_MEDIUM, 20, true},
{"loud sound",       SENSOR_SOUND, TRIG_LOUD,      80.0f, PATTERN_SLOW,   10, true},
```

| Field | Meaning |
|---|---|
| `purpose` | Printed on Serial. Not sent over BLE |
| `sensor` | `SENSOR_SOUND` (1) or `SENSOR_TEMP` (2) |
| `trigger` | `TRIG_LOUD` (1), `TRIG_TONE_3500` (2), or `TRIG_TEMP_C` (3) |
| `threshold` | Amplitude counts, tone score, or degrees Celsius |
| `pattern` | 1 slow, 2 medium, 3 fast |
| `priority` | Higher number wins |
| `enabled` | `false` skips the row |

To add a purpose, add another brace-initialized row. The sketch counts the rows with `sizeof`. Phone editing of this table over BLE is named as later work in the branch README. This commit does not implement it.

## Detector constants

These numbers describe the measurement. They are separate from the event table.

Sound:

| Constant | Value | Role |
|---|---|---|
| `PIN_MIC` | A0 | MAX4466 analog output |
| `AMP_SAMPLES` | 64 | Peak-to-peak loudness burst |
| `TONE_SAMPLES` | 512 | Capture used for frequency |
| `PEAK_FREQ_MIN_HZ` | 200 | First bin of the peak search |
| `PEAK_FREQ_MAX_HZ` | 4500 | Last bin, also limited by the Nyquist estimate |
| `PEAK_FREQ_STEP_HZ` | 100 | Search step |
| `FIRE_TARGET_HZ` | 3500 | Bin scored for the tone row |
| `FIRE_FREQ_MIN_HZ` | 2800 | Low edge of a buzzer-like peak |
| `FIRE_FREQ_MAX_HZ` | 4200 | High edge of a buzzer-like peak |
| `FIRE_SCORE_HARD_MIN` | 300 | A 3500 Hz score above this is a tone by itself |
| `FIRE_AMP_MIN` | 40 | A band peak quieter than this is ignored |
| `TONE_HIT_FRAMES` | 2 | Required consecutive tone frames |
| `MIN_FS_FOR_TONE_HZ` | 8000 | Sample rate required before a tone is trusted |

A tone frame is accepted only when the measured sample rate is at least 8000 Hz, and either the 3500 Hz score is above 300, or the strongest bin is inside 2800–4200 Hz and amplitude is at least 40. The fire row then also requires the score to be at least the row threshold (50) or above 300. Two such frames in a row set `toneHit`.

Frequency math is a Goertzel sweep. The sketch subtracts 512 from each 10-bit sample, searches every 100 Hz, and divides the 3500 Hz magnitude by the capture RMS. RMS below 1 is treated as 1 so silence does not divide by zero.

The SAMD21 ADC is too slow at the default prescaler to see 3500 Hz. `configureFastADC()` sets 10-bit resolution, prescaler DIV16, and sample length `0x02`. The sketch calls this after `BLE.begin()`. Radio startup comes first so the NINA module can start before the ADC registers change.

Temperature:

| Constant | Value |
|---|---|
| Sample period | 500 ms |
| Bus | `Wire.begin()` on A4 and A5 |
| Invalid read | `isnan` clears `tempOk` and keeps the previous object temperature unused |

Radio:

| Constant | Value |
|---|---|
| `EVENT_HOLD_MS` | 5000. The last winning pattern stays on the air this long after the row goes false |
| `BLE_STATUS_MS` | 5000. Serial repeats the advertised name on this period |
| Loop delay | 20 ms at the end of `loop()` |
| BLE start | Up to 5 attempts, 750 ms apart |
| Board id | 8 hex digits from the 32-bit word at `0x0080A048` |

The advertised name is `SMARTIFY-<8 hex digits>-<code>` with the code printed as three digits. The characteristic value is the same code as a 16-bit integer. The name and the characteristic update only when the code changes.

Service UUID: `19b10000-e8f2-537e-4f6c-d104768a1214`.

Characteristic UUID: `19b10001-e8f2-537e-4f6c-d104768a1214`, read and notify.

## Upload

Libraries, from the Arduino Library Manager: **ArduinoBLE** and **Adafruit MLX90614 Library**. Do not install or include WiFiNINA in this sketch.

From the sensor-module snapshot root:

```bash
arduino-cli compile --fqbn arduino:samd:nano_33_iot src/sensor_module
arduino-cli upload -p /dev/cu.usbmodem* --fqbn arduino:samd:nano_33_iot src/sensor_module
```

Replace the port with the port from `arduino-cli board list`. Serial Monitor is 115200. The sketch waits up to 5 seconds for Serial to open, then continues.

A healthy boot prints `=== sensor_module boot ===`, the BLE attempt lines, `Mic fs=` followed by a sample rate, `MLX90614 OK` or the missing-sensor line, and the event table. Each loop prints amplitude, peak frequency, `score_3500`, object temperature when valid, and the held event.

Trust tone detection only when `Mic fs=` is at least 8000. Below that, `fsOk` stays false and the fire row cannot trip.

## What this module does not do

It does not send the 24-byte household manufacturer packet. It does not accept phone connections for history or settings. The unified bracelet in the shared-platform snapshot listens for that other packet. Treat this module as its own radio design until a later firmware translates the table into household events.
