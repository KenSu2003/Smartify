# Hardware handoff — bracelet phone link

The phone BLE service is implemented in `firmware/SmartifyBracelet`. The iPhone app in `ios/Smartify` uses the same 20-byte packets. Builds and software tests pass. Next: install both on hardware and run the [bench guide](Bench-Guide.md).

## Implemented

| Component | Location | Behavior |
|---|---|---|
| BLE peripheral | `SmartifyBracelet.ino` | Advertises after startup and disconnect; exposes twelve characteristics |
| Packet and session logic | `PhoneLink.h` | Validates 20-byte packets; caches eight results; rejects old IDs; returns BUSY during an active preview |
| Preview scheduler | `PhoneLink.h` and `applyMotor()` | Slow, medium and fast effect-14 rhythms, five seconds each; stops on exit or disconnect |
| iPhone | `CoreBluetoothTransport.swift` and `SmartifyCore` | Connects, subscribes, reads information and matches each command to its Result |
| Compatibility test | `scripts/check_protocol.py` | Generates C++ packets and checks them with the Swift codec |

The UUID suffix is `-E8F2-537E-4F6C-D104768A1214`: service `19B20000`, info `19B20001`, command `19B20002`, result `19B20003`, sync control `19B20004`, snapshot `19B20005`, event `19B20006`, phone-alert status `19B20007`, encrypted master control `19B20008`, settings control `19B20009`, settings status `19B2000A` and settings data `19B2000B`. See the [BLE contract](../ios/Smartify/Docs/Bracelet-BLE-Interface.md) for byte tables and examples.

Build the [unified sketch](../firmware/SmartifyBracelet/README.md). It uses pattern version 2 and the prototype's 600/300/150 ms cycles. The current app accepts both pattern versions; its existing test button uses medium on version 2. The unified firmware uses 20-byte commands. The iPhone app also supports the standalone one-byte prototype for vibration tests.

## Hardware integration tasks

1. Confirm the Nano 33 IoT, NINA version, supply, ERM motor and driver wiring. The driver uses library 1 and effect 14. Confirm its drive voltage against the motor rating.
2. Measure all three five-second rhythms: 600/300/150 ms periods, with GO during each first half-cycle. Record the physical waveform, intensity, I2C/radio latency and disconnect stopping.
3. Verify discovery after a battery restart, an idle connection beyond two minutes and reconnect after disconnect. Serial setup is optional.
4. Upload the doorbell and acoustic variants and run the [household acceptance matrix](Household-Alerts.md#hardware-acceptance). Verify source IDs, all three patterns, priority, repeat delivery and sync.
5. Measure node-to-motor latency, packet loss and phone coexistence with the installed NINA firmware. Record power using the supplied CSV template.
6. Enable `SMARTIFY_CONCURRENT_RADIO_VERIFIED` only after the concurrent-radio checks pass. Bit 1 enables finite preview; bit 2 identifies the paired phone-alert interface.

## Event journal integration

The [event sync interface](Event-Sync.md) is implemented. `HouseholdAlerts` now feeds received events and final outcomes into `eventJournal.record`. Scan startup controls receiver state. Test actual node identity/session counters, duplicate delivery, buffer overflow, interrupted sync, board reboot and receiver recovery using the acceptance table in that document. Sync does not activate the motor.

Sync remains available during a preview. A fresh board returns an empty snapshot. Manual previews do not create household event records.

## Integration order

Run the phone-link and household bench matrices. Measure and agree the vibration patterns before updating the teaching animation. Bracelet time synchronization and one independent alarm are implemented. Run the [alarm hardware checks](Bracelet-Wake-Alarm.md#hardware-acceptance) for battery operation, cancellation, restart and clock drift. Repeating bracelet reminders remain future work.

## iPhone alarms and phone notifications

The phone team has implemented system iPhone alarms on iOS 26+ while retaining the app's iOS 17 minimum. When enabled for an alarm, bracelet vibration requires Smartify in the foreground and a connected, ready bracelet. With the settings interface it uses alarm command 7 and requires the Smartify alarms switch to be enabled. Older firmware uses preview command 4. Both use the medium five-second pattern on version 2. Phone-alert mode retains the connection in the background; ordinary setup sessions disconnect. iPhone alarms continue through AlarmKit. The separate Bracelet alarm saves one one-time schedule in firmware and runs while the phone is disconnected.

Event notifications are delivered after a completed sync is saved, when enabled and authorized. Only new event IDs with an age from zero through 30 seconds qualify. Household events reach the bracelet directly. The phone reads them after connection or Sync now.

ANCS pairing, one-phone bond storage, continuous connection, category vibration, priority, deduplication and per-app/call filtering are implemented. Doorbell, sound, fire and Smartify alarm vibrations also have independent switches. App discovery and policy persistence use the [settings interface](Bracelet-Alert-Settings.md). Run the [phone-alert hardware matrix](Phone-Alerts.md#hardware-acceptance) to validate NINA encryption, locked-phone delivery and motor output.
