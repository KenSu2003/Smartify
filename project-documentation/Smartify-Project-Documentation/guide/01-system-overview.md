# System overview

Smartify is a screenless wrist bracelet that vibrates when something happens in a home, plus the phone software that sets it up and reads its history.

There are four firmware programs. Two phone apps and a browser demo are the user interface.

| Firmware | Path |
|---|---|
| Fire alarm | `source/fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino` |
| Doorbell | `source/shared-platform/firmware/SmartifyDoorbell/` |
| Sensor module | `source/sensor_module/src/sensor_module/sensor_module.ino` |
| Bracelet | `source/shared-platform/firmware/SmartifyBracelet/` |

On branch `development` those paths are `fire-alarm/`, `firmware/SmartifyDoorbell/`, `sensor_module/`, and `firmware/SmartifyBracelet/`. `firmware/libraries/SmartifySensors/` is the packet library used by the doorbell and the bracelet.

## What each part does

| Part | Board | Role |
|---|---|---|
| Heat alarm | ESP32-WROOM-32E | Reads an MLX90614. At or above 60 °C object temperature, holds an SFM-27 buzzer on. The buzzer is the audible cue. This board has no radio. |
| Sensor module | Arduino Nano 33 IoT | One module with a MAX4466 microphone and an MLX90614. A table of events maps a reading to a bracelet pattern and advertises that pattern. |
| Doorbell node | Arduino Nano 33 IoT | Two buttons, a local chime, two LEDs. Each accepted press broadcasts a doorbell event. Mute silences the local chime only. |
| Bracelet | Arduino Nano 33 IoT, DRV2605L, ERM motor | Scans for household events, plays three rhythms, keeps a 32-event journal, and accepts a phone connection. |
| iPhone app | iOS 17+ | Real Bluetooth control, history, alarms, and optional notification forwarding. |
| Android app | Android 8.0 / API 26+ | Same product surface, with its own notification relay. |
| Browser demo | Any desktop browser | Same screens, fully simulated. It never talks to a bracelet. |

The heat alarm, the sensor module, and the phone-and-bracelet platform were developed on separate branches. The doorbell and the bracelet use the 24-byte household packet. The sensor module advertises its own pattern code. See [Radio protocols](08-protocols.md).

## Event path on the shared platform

1. The heat alarm turns the SFM-27 on and leaves it on while the surface stays hot. The tone is a steady active-buzzer pitch near 3.5 kHz.
2. The sensor module samples the MAX4466 and, when present, the MLX90614. The winning row in `kEvents[]` sets the advertised pattern. A 3500 Hz tone selects fire. Object temperature at or above 60 °C selects high temperature. A loud non-tone sound selects the slow pattern.
3. The doorbell node counts each new press and broadcasts it, including while muted.
4. The bracelet scans, keeps the newest event per source, and plays a rhythm. Fire is fast, doorbell is medium, sound is slow. A higher priority interrupts a lower one. Each rhythm lasts five seconds.
5. The phone connects, reads device information, syncs up to 32 stored outcomes, and can send a test vibration. With phone alerts enabled, the bracelet can also vibrate for a call or a chosen app.

## Sensor-module path

The sensor module reads the microphone and, when the MLX90614 is present, object temperature. It walks a table called `kEvents[]`. The highest-priority matching row wins. The module then advertises `SMARTIFY-<board id>-<pattern>` for five seconds after the reading goes quiet.

Default rows:

| Purpose | Sensor | Trigger | Threshold | Pattern | Priority |
|---|---|---|---|---|---|
| Fire alarm | Sound | Energy near 3500 Hz | Score 50, or score above 300 | Fast `003` | 30 |
| High temperature | Temperature | Object °C | 60 °C | Medium `002` | 20 |
| Loud sound | Sound | Peak-to-peak amplitude | 80 | Slow `001` | 10 |

The temperature row fires from the MLX90614 alone. The fire row fires from the 3500 Hz tone of the heat-alarm buzzer.

## Vibration rhythms

All three bracelet rhythms use the DRV2605L in ERM mode, library 1, effect 14. The motor is driven during the first half of each cycle and stopped during the second half. Playback ends at five seconds.

| Code | Name | Period | Drive window |
|---|---|---|---|
| 1 | Slow | 600 ms | First 300 ms |
| 2 | Medium | 300 ms | First 150 ms |
| 3 | Fast | 150 ms | First 75 ms |

On the shared platform, household events use those codes as fire = 3, doorbell = 2, sound = 1. The sensor module puts the same codes in the advertised name when its own table selects them.

## What a phone can do

The native apps connect to the unified bracelet firmware. They read device information, send one vibration at a time, sync history, and store that history on the phone. iPhone can forward calls and notifications through ANCS. Android forwards a category and a session id through an encrypted relay. Neither path sends notification title or body text to the bracelet.

The browser edition copies the screens and the English interface. Every connection, vibration, and alarm confirmation in the browser is simulated.

Welcome on the apps shows the names Tianji Li, Ken Su, and Raul Ng Tang, then continues after 2.5 seconds.
