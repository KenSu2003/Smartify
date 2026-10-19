# Phone-link bench guide

## Equipment and evidence

Use the bracelet prototype: Arduino Nano 33 IoT, DRV2605L at I2C address 0x5A, and the existing ERM motor configuration. The existing branch uses SDA=A4, SCL=A5 and common GND. Confirm the driver's actual supply, motor rating and wiring with the hardware team before changing hardware. The bracelet is screenless. Setup uses serial input until the team selects a button and GPIO.

Prepare an iPhone with iOS 17+, a Mac with Xcode, and a USB connection to the board. Preserve the team's known working firmware/source revision before a bench upload. The steps below cover the first physical installation of this firmware.

## Build and install

1. Run the three checks in the root README. `sh scripts/build_firmware.sh` compiles the sketch. Upload it in step 2.
2. Identify the actual board with `arduino-cli board list`. After confirming it is the intended bracelet, upload the compiled sketch through Arduino IDE/CLI using `arduino:samd:nano_33_iot`. Use the port reported for the connected bracelet. The profile is `nano33iot`; retain the original sketch for rollback.
3. Open `ios/Smartify/Smartify.xcodeproj`, select the Smartify scheme, select your development team under Signing & Capabilities, and select the connected iPhone. Complete the trust and Developer Mode prompts on the iPhone. Run the app. Device installation requires a signed build.
4. Open a serial monitor at 115200 baud, with newline line endings. The firmware prints its bench status. `status` repeats the information. If the motor is unavailable, connection and information reading remain possible but testing is disabled. A radio/identity failure prevents advertising.
5. Type `setup`. In the app open **Devices → Scan for bracelet → Smartify Bracelet**. Verify the displayed Device ID against the serial source ID.
6. Verify Mode is Setup and tap **Test vibration** once. Record the 20-byte COMMAND and RESULT in the serial log; diagnostic output is buffered until the preview stops. A full 12-record queue drops diagnostics and later reports the count, rather than delaying the motor. Confirm exactly one finite two-trigger pattern by observing the actual motor. Record both the app Result and the observed motor output.
7. Tap **Disconnect**, or type `exit`. The firmware stops its preview and advertising. A new `setup` command is required for another connection. There is no automatic vibration replay.

Setup closes after 30 seconds without a valid command, or 60 seconds total. Reads do not extend it; reconnecting/retyping setup cannot extend an existing window. The planned user flow replaces serial input with a physical setup gesture.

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

A radio link loss is observed after the controller's negotiated supervision timeout, not at the instant a phone disappears. Measure that latency. The firmware emits GO/STOP transitions at target offsets 0/150/300/450 ms, and effect14 plays a ROM waveform within those windows. Measure the resulting motor-on duration. Record I2C/driver or physical traces and tune only after the hardware team confirms the motor.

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

Use this build on the team bench. Device enrollment and bonding are planned before wider use; current BLE names, UUIDs and source IDs identify the device.
