# Smartify — team demos + iPhone bracelet link

## Try the demo on iPhone, Android or Web

Raul and Ken: download this **feat/shared-platform-demo** branch using **Code → Download ZIP**, then extract it. Open **web/Smartify-Demo.html** on a computer, or run the command below and open its printed phone URL in Safari/Chrome on the same Wi-Fi:

```sh
python3 scripts/run_demo.py --lan
```

Windows: `py -3 scripts/run_demo.py --lan`. Convenience launchers: `Start-Demo.command` (Mac), `Start-Demo.cmd` (Windows). No front-end package installation is required. Phone access needs Python 3.9+ on the computer only.

**[Full team walkthrough and setup](web/README.md)** · **[Browser-demo validation](docs/Shared-Demo-Validation.md)**

The responsive browser editions retain the English v13 design, screenless interactive 3D model, part/wiring focus, prototype photo transitions, welcome credits and simulated reminder flows. They cannot connect to or vibrate a real bracelet. The Android edition is a browser demo, not an APK. The native iPhone project below is the real BLE implementation.

## Native iPhone + bracelet phone link

This development branch contains the native English iPhone app and a matching Nano 33 IoT **bench firmware** for the screenless bracelet. The first milestone is: connect → read device information → request one finite vibration → receive a correlated application result.

The original `bracelet`, `doorbell-node`, `acoustic_node`, `acoustic_demo` and `fire-alarm` branches are unchanged. This branch starts from `main` and adds the integration work under separate directories.

## Start here

- Open [`ios/Smartify/Smartify.xcodeproj`](ios/Smartify/Smartify.xcodeproj) in Xcode. Select the Smartify scheme. The existing smoked-black/platinum-silver/moon-white interface and offline screenless 3D explorer are retained.
- Read the [bench guide](docs/Bench-Guide.md) before using a physical board. Nothing is uploaded to hardware by the build/test scripts.
- For Raul: [implemented interfaces and remaining hardware work](docs/Raul-Handoff.md), plus the [exact 20-byte BLE contract](ios/Smartify/Docs/Raul-BLE-Interface.md).
- [Validation and limitations](docs/Validation.md) distinguishes software tests from pending real-radio and motor measurements.

## What works in code

**iPhone:** service-filtered discovery, explicit device selection, DeviceInfo read, Result subscription, one serialized vibration command, timeout/disconnect/background cleanup, and explicit Debug-only simulation. Release has no simulated transport. All interface text is English.

**Bracelet bench firmware:** bounded phone setup, the matching three GATT characteristics, strict validation, eight cached results, old-ID rejection, finite nonblocking effect triggers, and immediate software cancellation on disconnect/timeout. Device information remains readable if motor initialization fails; its preview capability is then absent. No motor activity occurs on boot. Setup requires the explicit serial `setup` command because the actual setup-button wiring is not established.

**Not yet integrated:** household sensor reception/recovery, confirmed central/peripheral coexistence, persistent time/alarm configuration, pairing/security for deployment, and a physical setup gesture. This phone-link image must not be treated as the finished household-alert firmware. A build or an OK Result is not proof of motor movement.

## Reproduce checks

From repository root:

```sh
sh scripts/test_firmware.sh
python3 scripts/check_protocol.py
sh scripts/build_firmware.sh
```

Requirements: C++11 compiler with Address/UndefinedBehavior sanitizers, Python 3, Xcode/Swift, Arduino CLI. The firmware build uses `firmware/SmartifyBracelet/sketch.yaml` to pin SAMD 1.8.14, ArduinoBLE 1.4.1, DRV2605 1.2.4 and BusIO 1.17.4. Optional environment variables: `ARDUINO_CLI`, `ARDUINO_CONFIG_FILE`, `SMARTIFY_FIRMWARE_BUILD`. Build outputs default to `/tmp`.

Native app checks and signing instructions are in [the iPhone README](ios/Smartify/README.md). No extra native runtime package is needed. The source includes tests and resources; no local course-folder files are required to build it. Optional asset-regeneration scripts retain their original course-workspace inputs; the generated assets are already included.
