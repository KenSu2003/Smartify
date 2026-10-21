# Unified bracelet firmware

Use this sketch with the native Smartify app. It combines the three prototype vibration rhythms, household sensor reception, device information, command results, event synchronization and iPhone ANCS notifications.

Target: Arduino Nano 33 IoT, DRV2605L and ERM motor. Dependencies are pinned in `sketch.yaml`: SAMD 1.8.14, ArduinoBLE 1.4.1, Adafruit DRV2605 1.2.4, BusIO 1.17.4 and FlashStorage 1.0.0.

## Build

Install Arduino CLI and run from the repository root:

```sh
arduino-cli core update-index
arduino-cli lib update-index
sh scripts/build_firmware.sh
```

The `nano33iot` profile installs its pinned dependencies on the first build. Internet access is needed for those downloads. Output goes to `/tmp/smartify-bracelet-profile-build`. Set `ARDUINO_CLI`, `ARDUINO_CONFIG_FILE` or `SMARTIFY_FIRMWARE_BUILD` to use another executable, configuration or output folder.

## Upload and connect

1. Connect the bracelet over USB. Run `arduino-cli board list` and note its serial port.
2. Replace `YOUR_BRACELET_PORT` below with that port:

   ```sh
   arduino-cli upload --profile nano33iot --port YOUR_BRACELET_PORT \
     --input-dir /tmp/smartify-bracelet-profile-build firmware/SmartifyBracelet
   arduino-cli monitor --port YOUR_BRACELET_PORT --config baudrate=115200
   ```

   If you changed the build folder or CLI configuration, use the same values for upload.
3. Send `setup` with a newline. In the iPhone app, open **Bracelet → Scan for bracelet → Smartify Bracelet**.
4. Compare Device ID with the serial `source` value. Let the first sync finish, then tap **Test vibration**.
5. Tap **Disconnect** or send `exit` to stop and close setup. Send `setup` again for another connection.

Setup closes after 30 seconds without a valid preview command or 60 seconds total. Nothing vibrates on boot.

Startup gives the radio 750 ms before the first attempt. A failed BLE start calls `BLE.end()` and retries after 750 ms. Motor initialization follows radio startup and retries every 500 ms while alerts are idle. The phone can connect and sync while a missing motor is reported as unavailable; a recovered motor enables previews after the app refreshes device information.

If upload reports **No device found**, double-press the board's RESET button to enter the bootloader. Run `arduino-cli board list` again and upload using the bootloader's current port.

## Standalone prototype compatibility

The standalone `bracelet/src/ble_patterns.cpp` prototype and this sketch advertise the same service UUID. The iPhone app supports both layouts. The standalone prototype uses one readable/writable vibration-code characteristic and works on battery power. Scan, select it and tap **Test vibration**. The app sends code 2 for five seconds and code 0 on disconnect. Codes 1 and 3 retain the slow and fast rhythms.

The standalone protocol acknowledges Bluetooth writes. This unified sketch adds device information, command results, event sync and phone alerts. Those features require uploading this sketch to the bracelet.

An unsupported characteristic layout shows **Firmware update needed** with a link to this guide. After uploading this sketch, send `setup` and scan again. Bluetooth discovery errors offer another scan.

## Patterns and interface

| Command value | Rhythm | Period | Trigger window |
|---:|---|---:|---:|
| 1 | Slow | 600 ms | First 300 ms of each cycle |
| 2 | Medium | 300 ms | First 150 ms of each cycle |
| 3 | Fast | 150 ms | First 75 ms of each cycle |

Each pattern ends at five seconds. All use ERM, library 1, effect 14. The driver keeps the existing initialization values; the hardware team should measure the waveform and confirm drive voltage for the installed motor.

DeviceInfo reports protocol version 1 and pattern version 2. The original eight characteristics use the existing [20-byte contracts](../../ios/Smartify/Docs/Bracelet-BLE-Interface.md). Write commands to `19B20002`, then read or subscribe to Result at `19B20003`. `19B20001` is read-only DeviceInfo. This sketch uses these packets; the standalone prototype keeps its one-byte interface. Three additional encrypted characteristics provide [bracelet alert settings](../../docs/Bracelet-Alert-Settings.md).

An active pattern returns BUSY for a new preview. Identical request IDs return their cached result. Disconnect stops phone playback; household playback continues. Event sync can run during playback and does not change its duration. Manual previews do not create household events.

The receiver starts scanning at boot. A fresh board reports an empty history and its scan state. Doorbell, sound and fire events use medium, slow and fast respectively. See [node builds, packet format and hardware checks](../../docs/Household-Alerts.md).

Use the [bench guide](../../docs/Bench-Guide.md) to test all three patterns, packet handling, event sync and disconnect timing.

## Calls and app notifications

After connecting, enable **Home → Settings → Bracelet alerts → Phone alerts**. Accept pairing and notification sharing. Choose incoming calls, individual apps, doorbell, sound, fire and Smartify alarm vibrations on the same page. Enabled phone mode keeps advertising across disconnects and reboot. The existing 30/60-second limits apply while phone alerts are off.

USB `forget` clears the saved phone bond. Firmware upload erases its flash storage; forget the device in iPhone Bluetooth settings and pair again after flashing. USB `exit` closes the current session.

See [Phone-Alerts.md](../../docs/Phone-Alerts.md) for ANCS support, priorities, deduplication, packet layouts and hardware tests. The receiver is integrated; radio coexistence and physical output require bench measurements.
