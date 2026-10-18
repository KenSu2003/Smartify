# Phone-link bench guide

## Equipment and evidence

Use the identified Raul prototype: Arduino Nano 33 IoT, DRV2605L at I2C address 0x5A, and the existing ERM motor configuration. The existing branch uses SDA=A4, SCL=A5 and common GND. Confirm the driver's actual supply, motor rating and wiring with Raul before changing hardware. This implementation does not introduce a screen or a speculative button pin.

Prepare an iPhone with iOS 17+, a Mac with Xcode, and a USB connection to the board. Preserve the team's known working firmware/source revision before a bench upload. No board was connected during implementation and no upload was performed.

## Build and install

1. Run the three checks in the root README. `sh scripts/build_firmware.sh` compiles only; it never selects a serial port or uploads.
2. Identify the actual board with `arduino-cli board list`. After confirming it is the intended bracelet, upload the compiled sketch through Arduino IDE/CLI using `arduino:samd:nano_33_iot`. Do not use a remembered `/dev/cu...` port from another device. The profile is `nano33iot`; retain the original sketch for rollback.
3. Open `ios/Smartify/Smartify.xcodeproj`, select the Smartify scheme, select your development team under Signing & Capabilities, and select the connected iPhone. Accept normal on-device trust/Developer Mode prompts yourself. Run the app. The unsigned device build alone cannot be installed.
4. Open a serial monitor at 115200 baud, with newline line endings. The firmware prints its bench status. `status` repeats the information. If the motor is unavailable, connection and information reading remain possible but testing is disabled. A radio/identity failure prevents advertising.
5. Type `setup`. In the app open **Devices → Scan for bracelet → Smartify Bracelet**. Verify the displayed Device ID against the serial source ID.
6. Verify Mode is Setup and tap **Test vibration** once. Record the 20-byte COMMAND and RESULT in the serial log; diagnostic output is buffered until the preview stops. A full 12-record queue drops diagnostics and later reports the count, rather than delaying the motor. Confirm exactly one finite two-trigger pattern by observing the actual motor. Acceptance in the app alone is insufficient.
7. Tap **Disconnect**, or type `exit`. The firmware stops its preview and advertising. A new `setup` command is required for another connection. There is no automatic vibration replay.

Setup closes after 30 seconds without a valid command, or 60 seconds total. Reads do not extend it; reconnecting/retyping setup cannot extend an existing window. Serial entry is a temporary engineering mechanism, not the intended end-user experience.

## Record this matrix

| Scenario | Required observation | Status |
|---|---|---|
| Scan/connect/read | Correct service and physical identity; Result subscription succeeds | Pending physical bench |
| One preview | One request, correlated OK, measured finite physical waveform | Pending physical bench |
| Same request ID, identical bytes | Cached result; no second vibration | Host-tested; physical injection pending |
| Same ID with changed bytes or old evicted ID | INVALID; no actuation | Host-tested; physical injection pending |
| Request while preview is active | BUSY; no unbounded queue | Host-tested; physical injection pending |
| Suppress Result notification | Phone unconfirmed after 3 seconds; no automatic replay | Native simulation-tested; real radio pending |
| Disconnect during preview | Software stop; no replay on reconnect | Host/native simulation-tested; real radio pending |
| Bluetooth off / app background | Phone readiness clears; firmware stops when disconnect is detected | Native simulation-tested; real radio pending |
| 30s idle / 60s absolute setup | Link closes, advertising stops, no new actuation | Host-tested; radio timing pending |
| Motor driver absent | DeviceInfo readable; preview capability absent | Core-tested; actual I2C disconnect pending |
| Power cycle | New nonzero boot session; no motor output until a command | Board code compiled; physical pending |
| Sensor recovery / coexistence | Two-node recovery and measured topology | Not implemented in this bench image |

A radio link loss is observed after the controller's negotiated supervision timeout, not at the instant a phone disappears. Measure that latency. The firmware emits GO/STOP transitions at target offsets 0/150/300/450 ms, but effect14 is a ROM waveform: actual continuous motor-on time is not guaranteed to equal a trigger window. Record I2C/driver or physical traces and tune only after Raul confirms the motor.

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

BLE names, UUIDs and source IDs are identifiers, not authentication. This image has no deployed enrollment/bonding flow. Use it for the controlled team bench milestone only.
