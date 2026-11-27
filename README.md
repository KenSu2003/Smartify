# Smartify

The `development` branch holds the essential source for the whole project.

| Part | Path on this branch | Recorded commit |
|---|---|---|
| Heat alarm | `fire-alarm/` | `fire-alarm` at `2a0ac4a` |
| Sound and temperature sensor module, including the KiCad project | `sensor_module/` | `sensor_module` at `ecfcbde` |
| Bracelet, doorbell, iPhone, Android, and browser | repository root | `feat/shared-platform-demo` at `3d87afb` |

Open these files first:

- Heat alarm sketch: `fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino`. Wiring note: `fire-alarm/fire-alarm/README.md`.
- Sensor sketch: `sensor_module/src/sensor_module/sensor_module.ino`. Event table and wiring: `sensor_module/src/README.md`. Board files: `sensor_module/schematics/sensor_module/sensor_module.kicad_pro`.
- Phone apps, bracelet, and doorbell: the sections below, then `firmware/SmartifyBracelet/README.md`.

The heat alarm has no radio. It holds an SFM-27 buzzer on while the MLX90614 object temperature stays at or above 60 °C. The sensor module listens for that tone and also reads its own thermometer. The doorbell and the bracelet use a separate 24-byte household packet. The last three digits of a `SMARTIFY-` name do not mean the same thing on the sensor module and on a household node.

Wiring, radio protocols, and the build order are in [project-documentation/Smartify-Project-Documentation/README.md](project-documentation/Smartify-Project-Documentation/README.md). Read that file first.

## Android app

Download [Smartify-Android.apk](android/downloads/Smartify-Android.apk) from this branch and open it on an Android 8.0+ phone. It starts with real Bluetooth connection. The native app includes event history, local alarms and notification choices. Simulation and the bracelet explorer are available through the development entry.

[Install and run](android/README.md) · [Android validation](docs/Android-Validation.md)

## Browser edition

Open **web/Smartify-Demo.html** on a computer, or run the command below and open its printed phone URL in Safari/Chrome on the same Wi-Fi:

```sh
python3 scripts/run_demo.py --lan
```

Windows: `py -3 scripts/run_demo.py --lan`. Convenience launchers: `Start-Demo.command` (Mac), `Start-Demo.cmd` (Windows). No front-end package installation is required. Phone access needs Python 3.9+ on the computer only.

**[Full team walkthrough and setup](web/README.md)** · **[Browser-demo validation](docs/Shared-Demo-Validation.md)**

The responsive browser editions retain the English v13 design, screenless interactive 3D model, part/wiring focus, prototype photo transitions, welcome credits and simulated reminder flows. They cannot connect to or vibrate a real bracelet. The native iPhone and Android projects implement BLE control. The browser edition runs a separate simulation.

## Native iPhone + bracelet phone link

This branch contains the native English iPhone app and matching Nano 33 IoT firmware for bench testing. The connection flow is: connect → read device information → request one finite vibration → receive the matching Result.

The unified firmware preserves the bracelet prototype's three rhythms: slow (600 ms), medium (300 ms) and fast (150 ms), each lasting five seconds. **Test vibration** uses medium. The packet codec supports all three; the current UI keeps one test button. DeviceInfo reports pattern version 2. The app also supports version 1 firmware.

The phone, bracelet, and doorbell code is organized under `ios`, `android`, `firmware`, `web` and `scripts`. The heat alarm and the sensor module on this branch are the heads of `fire-alarm` and `sensor_module`. Older prototypes remain on their historical branches.

## Start here

- Open [`ios/Smartify/Smartify.xcodeproj`](ios/Smartify/Smartify.xcodeproj) in Xcode. Select the Smartify scheme. The existing smoked-black/platinum-silver/moon-white interface and offline screenless 3D explorer are retained.
- Read the [bench guide](docs/Bench-Guide.md) before using a physical board. Upload steps are listed separately from build and test commands.
- Build and upload [`firmware/SmartifyBracelet`](firmware/SmartifyBracelet/README.md) for this app. It combines the three rhythms with DeviceInfo, command results, event sync and paired iPhone notifications.
- Hardware integration: [implemented interfaces and remaining hardware work](docs/Hardware-Handoff.md), plus the [exact 20-byte BLE contract](ios/Smartify/Docs/Bracelet-BLE-Interface.md).
- [Validation and limitations](docs/Validation.md) distinguishes software tests from pending real-radio and motor measurements.

## Event and status sync

The native iPhone app now syncs receiver status and the last 32 bracelet events after connection. It stores complete batches, shows three recent events on Home and keeps saved history available offline. See [event sync and hardware acceptance](docs/Event-Sync.md). The firmware receives numbered sensor broadcasts, schedules household vibrations and records their outcomes. See [household firmware, build steps and hardware checks](docs/Household-Alerts.md).

## Bracelet wake-up alarm

Open **Alarms → Set bracelet alarm** on iPhone to save one one-time alarm on the bracelet. It runs while the phone is disconnected. After bracelet power loss, reconnect and sync its clock. See [setup and hardware checks](docs/Bracelet-Wake-Alarm.md).

## Calls and app notifications

Enable **Phone alerts** in **Home → Settings → Bracelet alerts**. The paired bracelet receives incoming calls and shared iPhone notifications through ANCS. Control incoming calls separately and choose which discovered apps can vibrate the bracelet. Doorbell, sound, fire and Smartify alarms have their own vibration switches. Settings sync after reconnect. See [setup, vibration rules and hardware checks](docs/Phone-Alerts.md).

Android uses its notification listener after the user enables notification access. Calls have a separate switch, and discovered apps have individual choices. The relay sends a category and session UID. See [Android phone alerts](android/README.md#phone-alerts-and-privacy).

## What works in code

**iPhone:** service-filtered discovery, explicit device selection, DeviceInfo read, Result subscription, automatic event sync, persistent history, one serialized vibration command, timeout/disconnect cleanup, opt-in ANCS connections in the background, and a Debug simulation mode. Release uses the real BLE transport. All interface text is English.

**Bracelet firmware:** bounded setup, fourteen phone-service characteristics, household reception, three vibration patterns, event sync and paired phone notifications through iPhone ANCS or the encrypted Android relay. Calls preempt ordinary phone alerts. The firmware filters repeated UIDs, coalesces bursts, stores one phone bond and stops phone playback on disconnect. Device information remains readable if motor initialization fails; its preview capability is then absent. Motor output starts after an accepted sensor event, preview command or eligible shared notification. Serial `setup` opens the phone connection window while the setup button and GPIO are being selected.

**Next hardware work:** assemble the nodes, measure radio concurrency, classifier accuracy, motor output and power. One independent bracelet alarm is implemented; battery operation and overnight timing still need hardware checks. The physical setup gesture remains planned. Use the bench guide to measure motor output and radio behavior.

## Reproduce checks

From repository root:

```sh
sh scripts/test_firmware.sh
python3 scripts/check_protocol.py
python3 scripts/check_event_protocol.py
sh scripts/build_firmware.sh
sh scripts/build_sensor_nodes.sh
```

Requirements: C++11 compiler with Address/UndefinedBehavior sanitizers, Python 3, Xcode/Swift, Arduino CLI. The firmware build uses `firmware/SmartifyBracelet/sketch.yaml` to pin SAMD 1.8.14, ArduinoBLE 1.4.1, DRV2605 1.2.4, BusIO 1.17.4 and FlashStorage 1.0.0. Optional environment variables: `ARDUINO_CLI`, `ARDUINO_CONFIG_FILE`, `SMARTIFY_FIRMWARE_BUILD`. Build outputs default to `/tmp`.

Native app checks and signing instructions are in [the iPhone README](ios/Smartify/README.md). The native project includes its tests and resources and builds directly from this repository. Optional asset-regeneration scripts use the original course-workspace inputs; the generated assets are checked in.
