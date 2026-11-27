# Smartify project documentation

Start here. This folder is the Smartify team handoff for a future team. It explains what was built, which branch holds each part, and how to rebuild it.

Read the chapters in `guide/` in order. Build from branch `development`. The four firmware sketches are `fire_alarm/`, `doorbell/`, `sensor_module/`, and `bracelet/`. The phone apps are `apps/ios/` and `apps/android/`. The browser demo is `web/`.

`development` starts from `feat/shared-platform-demo` at `3d87afb` and adds the heat-alarm and sensor-module files from the commits below.

The recorded commits are from `https://github.com/KenSu2003/Smartify.git`:

| Work | Branch | Commit | Path on `development` |
|---|---|---|---|
| Phone apps, bracelet, doorbell node | `feat/shared-platform-demo` | `3d87afbe9f6c3734ff331bc7c1d259ae2522a4a4` | repository root, `bracelet/`, `doorbell/` |
| Sound and temperature sensor module, including the KiCad project | `sensor_module` | `ecfcbdea3a73145b4c22440e2e9148d69a4cdb18` | `sensor_module/` |
| ESP32 heat alarm that drives the buzzer | `fire-alarm` | `2a0ac4a2724c931a7be7559d3b74abe101a7fb1a` | `fire_alarm/` |

The fire-alarm branch name uses a hyphen. The sketch folder inside it is `fire_alarm`.

## Read this first

1. [System overview](guide/01-system-overview.md) — what the pieces do together.
2. [Repository map](guide/02-repository-map.md) — where each file lives, and which older branches were folded in.
3. [Hardware and wiring](guide/03-hardware-and-wiring.md) — boards, parts, pins, and power.
4. Pick the board you are building:
   - [Fire alarm](guide/04-fire-alarm.md)
   - [Sensor module](guide/05-sensor-module.md)
   - [Bracelet and doorbell](guide/06-bracelet-and-household.md)
   - [iPhone, Android, and browser](guide/07-phone-apps.md)
5. [Radio protocols](guide/08-protocols.md) — the two BLE designs. Read this before changing a name or a UUID.
6. [Build and replicate](guide/09-build-and-replicate.md) — tool versions and commands.
7. [Verification and open work](guide/10-verification-and-open-work.md) — what the software tests cover, and which bench measurements are still open.

## Two radios, do not mix them

The sensor module and the shared-platform household nodes both advertise a name shaped like `SMARTIFY-XXXXXXXX-NNN`. The last three digits mean different things.

| Last three digits | Sensor module (`sensor_module`) | Household nodes (`feat/shared-platform-demo`) |
|---|---|---|
| `000` | Idle | Idle |
| `001` | Slow vibration pattern | Fire |
| `002` | Medium vibration pattern | Doorbell |
| `003` | Fast vibration pattern | Sound |

The sensor module also exposes a connectable service `19b10000`. The household nodes are non-connectable and carry a 24-byte manufacturer payload. The unified bracelet receives the household payload. It does not decode the sensor-module service. Details are in [Radio protocols](guide/08-protocols.md).

## Where the code is

| You want | Open |
|---|---|
| Repository entry | `README.md` |
| Bracelet upload and radio profiles | `bracelet/README.md` |
| 20-byte phone BLE contract | `apps/ios/Smartify/Docs/Bracelet-BLE-Interface.md` |
| Household packet, priority, and bench matrix | `docs/Household-Alerts.md` |
| Phone-link bench steps | `docs/Bench-Guide.md` |
| iPhone build | `apps/ios/Smartify/README.md` |
| Android build and APK | `android/README.md` |
| Browser demo | `web/README.md` |
| Sensor-module sketch and event table | `sensor_module/sensor_module.ino` |
| Sensor-module KiCad project | `sensor_module/schematics/sensor_module/sensor_module.kicad_pro` |
| Heat-alarm sketch | `fire_alarm/fire_alarm.ino` |

## What this package leaves out

A local `.env` file is not part of the recorded design. The sensor schematic to open is `sensor_module/schematics/sensor_module/sensor_module.kicad_pro`.
