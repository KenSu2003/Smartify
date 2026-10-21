# Hardware handoff — bracelet phone link

The phone BLE service is implemented in `firmware/SmartifyBracelet`. The iPhone app in `ios/Smartify` uses the same 20-byte packets. Builds and software tests pass. Next: install both on hardware and run the [bench guide](Bench-Guide.md).

## Implemented

| Component | Location | Behavior |
|---|---|---|
| BLE peripheral | `SmartifyBracelet.ino` | Advertises during setup or persistent phone-alert mode; exposes eight characteristics |
| Packet and session logic | `PhoneLink.h` | Validates 20-byte packets; caches eight results; rejects old IDs; returns BUSY during an active preview |
| Preview scheduler | `PhoneLink.h` and `applyMotor()` | Slow, medium and fast effect-14 rhythms, five seconds each; stops on exit, disconnect or timeout |
| iPhone | `CoreBluetoothTransport.swift` and `SmartifyCore` | Connects, subscribes, reads information and matches each command to its Result |
| Compatibility test | `scripts/check_protocol.py` | Generates C++ packets and checks them with the Swift codec |

The UUID suffix is `-E8F2-537E-4F6C-D104768A1214`: service `19B20000`, info `19B20001`, command `19B20002`, result `19B20003`, sync control `19B20004`, snapshot `19B20005`, event `19B20006`, phone-alert status `19B20007` and encrypted control `19B20008`. See the [BLE contract](../ios/Smartify/Docs/Bracelet-BLE-Interface.md) for byte tables and examples.

Build the [unified sketch](../firmware/SmartifyBracelet/README.md). It uses pattern version 2 and the prototype's 600/300/150 ms cycles. The current app accepts both pattern versions; its existing test button uses medium on version 2. The raw one-byte/ASCII prototype interface has been replaced by the 20-byte command interface.

## Hardware integration tasks

1. Confirm the Nano 33 IoT, NINA version, supply, ERM motor and driver wiring. The driver uses library 1 and effect 14. Confirm its drive voltage against the motor rating.
2. Measure all three five-second rhythms: 600/300/150 ms periods, with GO during each first half-cycle. Record the physical waveform, intensity, I2C/radio latency and disconnect stopping.
3. Select the setup button, GPIO and gesture. Call `enterSetup` from that gesture. An active setup window keeps its original deadline.
4. Add the sensor receiver and alert arbiter. Call `setHouseholdPriority(true)` before a household alert takes control of the motor and `setHouseholdPriority(false)` when it ends. Phone-alert mode retains its link while suppressing phone playback.
5. Restore sensor reception after setup. Enter Normal mode after validating the sensor, subscribing and reading fresh state. Measure the proposed ten-second recovery target. With phone alerts off, the current firmware stays in Recovering mode with advertising off.
6. Test central/peripheral concurrency before enabling capability bit 0. Bit 1 enables finite preview; bit 2 identifies the paired phone-alert interface.

## Event journal integration

The [event sync interface](Event-Sync.md) is implemented. Feed verified sensor events into `eventJournal.record` and update receiver state from the real receiver. Its default is unavailable. Test actual node identity/session counters, duplicate delivery, buffer overflow, interrupted sync, board reboot and receiver recovery using the acceptance table in that document. Sync does not activate the motor or extend setup deadlines.

Sync remains available during a preview. A fresh board returns an empty snapshot. Manual previews do not create household event records.

## Integration order

Run the phone-link bench tests, then add the setup gesture and sensor receiver. Measure and agree the vibration patterns before updating the teaching animation. Bracelet time synchronization, independent alarm scheduling and daily reminder configuration remain planned after those steps.

## iPhone alarms and phone notifications

The phone team has implemented system iPhone alarms on iOS 26+ while retaining the app's iOS 17 minimum. When enabled for an alarm, bracelet vibration requires Smartify in the foreground and a connected, ready bracelet. It uses the existing preview command, with the medium five-second pattern on version 2. Phone-alert mode retains the connection in the background; ordinary setup sessions disconnect. iPhone alarms continue through AlarmKit. Independent bracelet scheduling still needs firmware support.

Event notifications are delivered after a completed sync is saved, when enabled and authorized. Only new event IDs with an age from zero through 30 seconds qualify. Continuous background household alerts still need receiver and radio integration.

ANCS pairing, one-phone bond storage, continuous connection, category vibration, priority and deduplication are implemented. Run the [phone-alert hardware matrix](Phone-Alerts.md#hardware-acceptance) to validate NINA encryption, locked-phone delivery and motor output.
