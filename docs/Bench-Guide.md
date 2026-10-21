# Phone-link bench guide

## Equipment and evidence

Use the bracelet prototype: Arduino Nano 33 IoT, DRV2605L at I2C address 0x5A, and the existing ERM motor configuration. The existing branch uses SDA=A4, SCL=A5 and common GND. Confirm the driver's actual supply, motor rating and wiring with the hardware team before changing hardware. The bracelet is screenless. Setup uses serial input until the team selects a button and GPIO.

Prepare an iPhone with iOS 17+, a Mac with Xcode, and a USB connection to the board. Preserve the team's known working firmware/source revision before a bench upload. The steps below cover the first physical installation of this firmware.

## Build and install

1. Run the three checks in the root README. `sh scripts/build_firmware.sh` compiles the unified sketch.
2. Follow the [upload commands](../firmware/SmartifyBracelet/README.md#upload-and-connect) using the bracelet's actual serial port. Use `firmware/SmartifyBracelet` and its `nano33iot` profile.
3. Open `ios/Smartify/Smartify.xcodeproj`, select the Smartify scheme, select your development team under Signing & Capabilities, and select the connected iPhone. Complete the trust and Developer Mode prompts on the iPhone. Run the app. Device installation requires a signed build.
4. Open a serial monitor at 115200 baud, with newline line endings. The firmware prints its bench status. `status` repeats the information. If the motor is unavailable, connection and information reading remain possible but testing is disabled. A radio/identity failure prevents advertising.
5. Type `setup`. In the app open **Bracelet → Scan for bracelet → Smartify Bracelet**. Open **Device details** and verify Device ID against the serial source ID.
6. Let the initial sync finish. A fresh board reports receiver unavailable and zero events. Tap **Test vibration** once: version 2 plays medium for five seconds. During playback, tap **Sync now**; it should finish with the same event count while playback continues. Record the COMMAND, matching RESULT and physical waveform. Serial diagnostics flush after playback; a full 12-record queue reports dropped diagnostics later.
7. Tap **Disconnect**, or type `exit`. The firmware stops its preview and advertising. A new `setup` command is required for another connection. There is no automatic vibration replay.

Setup closes after 30 seconds without a valid command, or 60 seconds total. Reads do not extend it; reconnecting/retyping setup cannot extend an existing window. The planned user flow replaces serial input with a physical setup gesture.

For calls and other app notifications, continue with [Phone alerts setup and acceptance](Phone-Alerts.md). Its persistent paired mode replaces setup timeouts only after opt-in.

## Test all three rhythms

The app's test button uses medium. To test slow and fast, disconnect the app, send `setup` again and connect a BLE client with a hex write editor. Read DeviceInfo at `19B20001` and check byte 16 is `02`. Subscribe to Result at `19B20003`, then write each packet below to Command at `19B20002` with response. Append the shared UUID suffix from the [BLE contract](../ios/Smartify/Docs/Bracelet-BLE-Interface.md).

| Rhythm | Request ID | 20-byte hex packet |
|---|---:|---|
| Slow | 42 | `01 04 2a 00 00 00 00 00 00 00 01 00 00 00 00 00 00 00 00 00` |
| Medium | 43 | `01 04 2b 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00` |
| Fast | 44 | `01 04 2c 00 00 00 00 00 00 00 03 00 00 00 00 00 00 00 00 00` |

Wait until each five-second pattern ends before sending the next. A Result echoes the operation and request ID; byte 6 is `00` for accepted. Repeating an accepted packet returns its cached Result without another vibration. A new request during playback returns `03` (BUSY); that request ID stays cached, so use a larger ID to try again.

The expected cycles are slow 600 ms, medium 300 ms and fast 150 ms. Each cycle triggers effect 14 during its first half and stops during its second half. Playback ends at five seconds, cutting the last pulse short when needed. The scheduler skips missed cycles instead of replaying them.

## Record this matrix

| Scenario | Required observation | Status |
|---|---|---|
| Scan/connect/read | Correct service and physical identity; Result subscription succeeds | Pending physical bench |
| Each of three patterns | One request, correlated OK, measured five-second rhythm | Pending physical bench |
| Sync during preview | Successful snapshot; same history; playback completes on time | Host-tested; real radio pending |
| Fresh-board sync | Valid empty snapshot; receiver unavailable; saved sync time advances | Host/core-tested; real radio pending |
| Same request ID, identical bytes | Cached result; no second vibration | Host-tested; physical injection pending |
| Same ID with changed bytes or old evicted ID | INVALID; no actuation | Host-tested; physical injection pending |
| Request while preview is active | BUSY; no unbounded queue | Host-tested; physical injection pending |
| Suppress Result notification | Phone unconfirmed after 3 seconds; no automatic replay | Native simulation-tested; real radio pending |
| Disconnect during preview | Software stop; no replay on reconnect | Host/native simulation-tested; real radio pending |
| Bluetooth off / app background with phone alerts off | Phone readiness clears; firmware stops when disconnect is detected | Native simulation-tested; real radio pending |
| 30s idle / 60s absolute setup | Link closes, advertising stops, no new actuation | Host-tested; radio timing pending |
| Motor driver absent | DeviceInfo readable; preview capability absent | Core-tested; actual I2C disconnect pending |
| Power cycle | New nonzero boot session; no motor output until a command | Board code compiled; physical pending |
| Sensor recovery / coexistence | Two-node recovery and measured topology | Not implemented in this bench image |

A radio link loss is observed after the controller's negotiated supervision timeout. Measure disconnect-to-stop latency. Effect 14 plays a ROM waveform within each trigger window; record I2C/driver or physical traces for all three rhythms and confirm the motor's rated drive voltage.

## Evidence record

Copy this into the test notes:

```text
Date / operator:
Git commit:
Board ID / serial port:
Nano / NINA radio version:
DRV2605L / ERM motor / supply:
iPhone model / iOS / signed app build:
DeviceInfo bytes:
COMMAND / RESULT bytes:
Observed motor waveform and duration:
Disconnect detection and motor-stop latency:
Setup idle / absolute timeout:
Sensor receiver firmware (not included here):
Outcome / issue / rollback revision:
```

Use this build on the team bench. Phone alerts use one saved phone bond; use USB `forget` and iPhone Bluetooth settings to change phones. BLE names, UUIDs and source IDs identify the device.
