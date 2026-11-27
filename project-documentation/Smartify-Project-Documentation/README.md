# Smartify project documentation

Start here. This folder is the Smartify team handoff for a future team. It explains what was built, which branch holds each part, and how to rebuild it.

Read the chapters in `guide/` in order. The documentation ZIP includes `source/`, a frozen copy of the three commits below. Branch `development` places that same essential source in one tree and does not keep a second copy under `source/`.

| ZIP path | Path on branch `development` |
|---|---|
| `source/shared-platform/` | repository root |
| `source/sensor_module/` | `sensor_module/` |
| `source/fire-alarm/` | `fire-alarm/` |

`development` at `bc0a59f` is that combined tree. It starts from `feat/shared-platform-demo` at `3d87afb` and adds the heat-alarm and sensor-module files from the commits below.

The package freezes three git commits from the private repository `https://github.com/KenSu2003/Smartify.git` on 27 November 2026:

| Work | Branch | Commit | Snapshot in this package |
|---|---|---|---|
| Phone apps, bracelet, doorbell node | `feat/shared-platform-demo` | `3d87afbe9f6c3734ff331bc7c1d259ae2522a4a4` | `source/shared-platform/` |
| Sound and temperature sensor module, including the KiCad project | `sensor_module` | `ecfcbdea3a73145b4c22440e2e9148d69a4cdb18` | `source/sensor_module/` |
| ESP32 heat alarm that drives the buzzer | `fire-alarm` | `2a0ac4a2724c931a7be7559d3b74abe101a7fb1a` | `source/fire-alarm/` |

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

## How the snapshots are laid out

`source/` is a byte-for-byte export of those three commits. Build from those trees. The long protocol tables, bench matrices, and app instructions already live inside the shared-platform snapshot. This guide points at them. It does not replace them.

Shared-platform paths below are relative to `source/shared-platform/`.

| You want | Open |
|---|---|
| Shared-platform entry | `source/shared-platform/README.md` |
| Bracelet upload and radio profiles | `source/shared-platform/firmware/SmartifyBracelet/README.md` |
| 20-byte phone BLE contract | `source/shared-platform/ios/Smartify/Docs/Bracelet-BLE-Interface.md` |
| Household packet, priority, and bench matrix | `source/shared-platform/docs/Household-Alerts.md` |
| Phone-link bench steps | `source/shared-platform/docs/Bench-Guide.md` |
| iPhone build | `source/shared-platform/ios/Smartify/README.md` |
| Android build and APK | `source/shared-platform/android/README.md` |
| Browser demo | `source/shared-platform/web/README.md` |
| Sensor-module sketch and event table | `source/sensor_module/src/sensor_module/sensor_module.ino` |
| Sensor-module KiCad project | `source/sensor_module/schematics/sensor_module/sensor_module.kicad_pro` |
| Heat-alarm sketch | `source/fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino` |

## What this package leaves out

Uncommitted files that were on a development machine are not part of these commits. That includes a local PlatformIO `bracelet/` tree, a `phone/sound-classifier` model file, local KiCad project-local files, and any `.env` file. Do not treat those as the recorded design. The recorded sensor schematic is the KiCad project in `source/sensor_module/schematics/`.
