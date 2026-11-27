# Repository map

Repository: `https://github.com/KenSu2003/Smartify.git`

`main` at the time of this package is `825fb71aac65512d92faed5fcbfbaa38529e8bf7`. That commit is the original import. The working product is not on `main`.

## Branch `development`

`development` at `bc0a59f` is the combined working tree. It contains the shared-platform tree at the repository root, the sensor module at `sensor_module/`, and the heat alarm at `fire-alarm/`. Those directories match the three commits below. Use this branch when the goal is to build every part without checking out three branches. Use the `source/` snapshots in this package when the goal is a frozen copy that does not depend on git.

## Branches in this package

### `feat/shared-platform-demo` at `3d87afb`

This is the integrated product. Snapshot: `source/shared-platform/`.

| Path | Contents |
|---|---|
| `firmware/SmartifyBracelet/` | Bracelet firmware |
| `firmware/SmartifyDoorbell/` | Doorbell firmware |
| `firmware/libraries/SmartifySensors/` | Packet library for the doorbell and the bracelet. Not a fifth board |
| `ios/Smartify/` | Native iPhone app, tests, and BLE contract |
| `android/` | Native Android app and `android/downloads/Smartify-Android.apk` |
| `web/` | Browser demo. `web/Smartify-Demo.html` is the file to open |
| `scripts/` | Firmware build, protocol checks, and demo server |
| `tests/` | Host-side C++ and Swift checks for the firmware logic |
| `docs/` | Bench guide, household alerts, phone alerts, validation, and design specs |

The newest commit on this branch, `3d87afb`, is "Fix missed iPhone alarm vibrations during bracelet sync". The product firmware in this tree is the doorbell and the bracelet. The other two firmware programs are the fire alarm and the sensor module, listed below.

### `sensor_module` at `ecfcbde`

Snapshot: `source/sensor_module/`.

| Path | Contents |
|---|---|
| `src/sensor_module/sensor_module.ino` | The sketch to upload |
| `src/README.md` | Event table, wiring, and upload commands |
| `schematics/sensor_module/` | KiCad schematic and PCB, project name `sensor_module` |

History on this branch, newest first:

| Commit | What it added |
|---|---|
| `ecfcbde` | Renamed the KiCad project from Untitled to `sensor_module` |
| `09d0f42` | Split firmware and KiCad into separate folders |
| `72c648a` | Sectioned the sketch around the event table |
| `8f1a267` | Configurable sound and temperature module |
| `b9deeab` | BLE name `SMARTIFY-<uuid>-001` on acoustic fire detect |
| `29daada` | Score above 300 is a hard fire trigger |
| `9a8d82d` | Tuned detection for an SFM-27 near 3.5 kHz |
| `4d88b20` | Tone filter and frequency estimate |
| `6f7f86f` | First Nano 33 IoT MAX4466 amplitude sketch |

`sensor_module` also contains the earlier ESP32 heat-alarm commit `2ed67f0` in its history. The maintained heat-alarm sketch is the `fire-alarm` branch, not this one.

### `fire-alarm` at `2a0ac4a`

Snapshot: `source/fire-alarm/`.

| Path | Contents |
|---|---|
| `fire-alarm/README.md` | Wiring and tuning |
| `fire-alarm/fire_alarm/fire_alarm.ino` | Heat alarm |
| `fire-alarm/serial_test/serial_test.ino` | ESP32 serial and LED check |

`2ed67f0` added the sketch. `2a0ac4a` changed the buzzer from a 200 ms beep to continuous on, so the acoustic detector would see a steady tone.

## Older branches that the shared platform absorbed

These heads were the inputs to the integration. They are not extra snapshots in this package. Their behavior that survived is in `source/shared-platform/`, and the provenance note is `source/shared-platform/docs/Provenance.md`.

| Branch | Commit at integration | What it contributed |
|---|---|---|
| `main` | `825fb71` | Repository base |
| `acoustic_node` | `e89db80` | Earlier microphone-only detector. The current sound and temperature firmware is `sensor_module` |
| `acoustic_demo` | `b9deeab` | Fire-detect advertisement experiment |
| `doorbell-node` | `0116c73` | Doorbell prototype and ArduinoBLE usage |
| `bracelet` | `d834341` | Motor setup, three rhythms, battery vibration prototype |
| `fire-alarm` | `2a0ac4a` | The buzzer the sensor module is tuned to hear |
| `feat/iphone-bracelet-link` | development branch named in the progress notes | Phone-link work that landed on the shared platform |

Motor settings copied from the bracelet prototype: Nano 33 IoT, DRV2605L, ERM, library 1, effect 14. Rhythm timings copied from the prototype: 600 ms, 300 ms, and 150 ms, each for five seconds.

## Other branch names

`feat/phone-sound-classifier` exists on the remote. It is not one of the three commits in this package, and the uncommitted `phone/sound-classifier` model on a development machine is not included. The sound and temperature behavior recorded here is the sensor module.
