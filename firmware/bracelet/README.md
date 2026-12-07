# Unified bracelet firmware

Use this sketch with the native Smartify apps. It combines the three prototype vibration rhythms, household sensor reception, device information, command results, event synchronization, iPhone ANCS notifications and the Android notification relay.

Target: Arduino Nano 33 IoT, DRV2605L and ERM motor. Both profiles pin SAMD 1.8.14, Adafruit DRV2605 1.2.4, BusIO 1.17.4 and FlashStorage 1.0.0.

Choose the radio profile for the installed NINA firmware:

| Profile | Radio libraries | NINA firmware |
|---|---|---|
| `nano33iot` | ArduinoBLE 1.4.1, UART | 1.2.0–2.0.0 |
| `nano33iot-nina3` | ArduinoBLE 2.1.0, Arduino_SpiNINA 0.0.2, SPI | 3.0.0 or later |

The bracelet with Device ID `52DECF4D` uses `nano33iot-nina3`. Its radio did not respond to the UART profile; the SPI profile starts scanning and initializes the motor. Profile selection changes the application build, not the NINA firmware. See [Arduino's compatibility table](https://github.com/arduino-libraries/ArduinoBLE#firmware-compatibility).

## Build

Install Arduino CLI and run from the repository root:

```sh
arduino-cli core update-index
arduino-cli lib update-index
sh firmware/bracelet/build.sh
```

The default profile is `nano33iot`. For the `52DECF4D` bracelet, build with:

```sh
SMARTIFY_FIRMWARE_PROFILE=nano33iot-nina3 sh firmware/bracelet/build.sh
```

Each profile installs its pinned dependencies on the first build. Internet access is needed for those downloads. Output goes to `/tmp/smartify-bracelet-profile-build`. Set `ARDUINO_CLI`, `ARDUINO_CONFIG_FILE` or `SMARTIFY_FIRMWARE_BUILD` to use another executable, configuration or output folder.

## Upload and connect

1. Connect the bracelet over USB. Run `arduino-cli board list` and note its serial port.
2. Replace `YOUR_BRACELET_PORT` below with that port:

   ```sh
   arduino-cli upload --profile nano33iot --port YOUR_BRACELET_PORT \
     --input-dir /tmp/smartify-bracelet-profile-build firmware/bracelet
   arduino-cli monitor --port YOUR_BRACELET_PORT --config baudrate=115200
   ```

   For the `52DECF4D` bracelet, use `--profile nano33iot-nina3` in the upload command. Use the same profile, build folder and CLI configuration for build and upload.
3. The bracelet advertises automatically after startup. In the iPhone app, open **Bracelet → Scan for bracelet → Smartify Bracelet**.
4. Compare Device ID with the serial `source` value. Let the first sync finish, then tap **Test vibration**.
5. Tap **Disconnect** to stop the preview. The bracelet resumes advertising for another connection.

App access stays available on USB or battery power, including when Phone alerts is off. Connections have no setup time limit. Household reception continues. USB `exit` pauses app access until `setup` or a restart; `setup` is a bench command, not a required connection step. Nothing vibrates on boot.

Startup configures phone advertising before starting the household scan. Reopening app access briefly pauses the scan while advertising is configured, then resumes reception. This keeps scan traffic from interrupting radio configuration on the SPI profile.

Household reception uses a 20 ms scan window every 100 ms. The remaining radio time supports phone discovery and connection. A failed scan configuration stops reception and retries after five seconds.

Startup gives the radio 750 ms before the first attempt. A failed BLE start calls `BLE.end()` and retries after 750 ms. Motor initialization follows radio startup and retries every 500 ms while alerts are idle. The phone can connect and sync while a missing motor is reported as unavailable; a recovered motor enables previews after the app refreshes device information.

If upload reports **No device found**, double-press the board's RESET button to enter the bootloader. Run `arduino-cli board list` again and upload using the bootloader's current port.

## Standalone prototype compatibility

The standalone [PlatformIO bracelet](../../prototypes/bracelet-platformio/src/ble_patterns.cpp) prototype and this sketch advertise the same service UUID. The iPhone app supports both layouts. The standalone prototype uses one readable/writable vibration-code characteristic and works on battery power. Scan, select it and tap **Test vibration**. The app sends code 2 for five seconds and code 0 on disconnect. Codes 1 and 3 retain the slow and fast rhythms.

The standalone protocol acknowledges Bluetooth writes. This unified sketch adds device information, command results, event sync and phone alerts. Those features require uploading this sketch to the bracelet.

An unsupported characteristic layout shows **Firmware update needed** with a link to this guide. After uploading this sketch, scan again. Bluetooth discovery errors offer another scan.

## Patterns and interface

| Command value | Rhythm | Period | Trigger window |
|---:|---|---:|---:|
| 1 | Slow | 600 ms | First 300 ms of each cycle |
| 2 | Medium | 300 ms | First 150 ms of each cycle |
| 3 | Fast | 150 ms | First 75 ms of each cycle |

Each pattern ends at five seconds. All use ERM, library 1, effect 14. The driver keeps the existing initialization values; the hardware team should measure the waveform and confirm drive voltage for the installed motor.

DeviceInfo reports protocol version 1 and pattern version 2. The original eight characteristics use the existing [20-byte contracts](../../apps/ios/Smartify/Docs/Bracelet-BLE-Interface.md). Write commands to `19B20002`, then read or subscribe to Result at `19B20003`. `19B20001` is read-only DeviceInfo. This sketch uses these packets; the standalone prototype keeps its one-byte interface. Three additional encrypted characteristics provide [bracelet alert settings](../../docs/Bracelet-Alert-Settings.md).

An active pattern returns BUSY for a new preview. Identical request IDs return their cached result. Disconnect stops phone playback; household playback continues. Event sync can run during playback and does not change its duration. Manual previews do not create household events.

The receiver starts scanning at boot. A fresh board reports an empty history and its scan state. Doorbell, sound and fire events use medium, slow and fast respectively. See [node builds, packet format and hardware checks](../../docs/Household-Alerts.md).

Use the [bench guide](../../docs/Bench-Guide.md) to test all three patterns, packet handling, event sync and disconnect timing.

## Calls and app notifications

After connecting, enable **Home → Settings → Bracelet alerts → Phone alerts**. Accept pairing and notification sharing. Choose incoming calls, individual apps, doorbell, sound, fire and Smartify alarm vibrations on the same page. Phone alerts controls notification forwarding. Scanning, connection and event sync also work with it off.

USB `forget` clears the saved phone bond and pauses app access until `setup` or a restart. Firmware upload erases its flash storage; forget the device in iPhone Bluetooth settings and pair again after flashing.

See [Phone-Alerts.md](../../docs/Phone-Alerts.md) for ANCS support, priorities, deduplication, packet layouts and hardware tests. The receiver is integrated; radio coexistence and physical output require bench measurements.

## Android notification relay

The optional encrypted characteristic `19B2000C-E8F2-537E-4F6C-D104768A1214` supports Read, Write with response and Notify. Every control and result packet is 20 bytes. Its receive buffer retains a 21st byte so oversized writes can be rejected. The initial readable result is version 1, operation 0, request ID 0, OK, disabled and zero counters.

Control bytes are version 1 at offset 0, operation at 1 and a positive little-endian request ID at 2–5. Operations 1 and 2 enable or disable; bytes 6–19 must be zero. Operations 3 and 4 report an event or removal: kind at 6 is 1 for calls or 2 for ordinary notifications, the nonzero UID occupies 7–10 and 11–19 must be zero. Request IDs increase per connection. Exact retries return their cached result; changed or expired request IDs cannot run again.

Result bytes are version 1 at offset 0, echoed operation at 1, echoed request ID at 2–5, status at 6, session enabled at 7, accepted count at 8–11, suppressed count at 12–15 and zeros at 16–19. Status values are OK 0, Invalid 1, Busy 2, StorageError 3, Unauthorized 4, Pending 5 and Unsupported 6. OK for an event confirms processing; the counters show whether scheduling accepted or suppressed it.

Enable and disable first return Pending. OK follows a verified bond-setting save. Disable stops relay playback immediately, including when the save later fails. Relay ownership invalidates ANCS discovery and callbacks for the connection. The existing iPhone characteristics and saved bond format remain unchanged. Android applies app filters locally; the relay carries no notification title, body or app identity. Firmware applies the call policy and the existing call, duplicate, coalescing and household priority rules.

Disconnect stops relay playback, resets request IDs and requires enable on the next connection. A saved enabled bond keeps phone-mode advertising after disconnect and startup. Only the existing bonded phone can authenticate; changing phones requires `forget` and pairing again.

Run `sh firmware/bracelet/test.sh` for sanitized protocol and production-adapter tests. The Android relay, nested ANCS handoff, failed saves, pending-disconnect recovery and startup reconnect are host-tested. Physical checks remain:

- Pair Android, confirm encrypted reads/writes, and reject a second phone while the first bond is saved.
- Enable and disable, check Pending then OK, and power-cycle to check retained phone-mode advertising.
- Send calls and ordinary notifications, remove the active UID, and measure motor priority with a household event.
- Disconnect during playback and during Pending enable; reconnect and verify that no event plays before enable.
- Test Android background forwarding and reconnect, then verify iPhone ANCS on its own paired session.

Run these checks on a team bench bracelet with the matching radio profile. See [validation results](../../docs/Validation.md) for completed physical checks.

## Independent wake-up alarm

The iPhone app can set, read and cancel one alarm stored on the bracelet. It continues while the phone is disconnected. After bracelet power loss, reconnect and sync its clock. See [Bracelet wake-up alarm](../../docs/Bracelet-Wake-Alarm.md) for the interface and acceptance steps.
