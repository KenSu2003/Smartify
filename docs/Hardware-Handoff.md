# Hardware handoff — bracelet phone link

The phone BLE service is implemented in `firmware/SmartifyBracelet`. The iPhone app in `ios/Smartify` uses the same 20-byte packets. Builds and software tests pass. Next: install both on hardware and run the [bench guide](Bench-Guide.md).

## Implemented

| Component | Location | Behavior |
|---|---|---|
| BLE peripheral | `SmartifyBracelet.ino` | Advertises during the bounded setup window; exposes DeviceInfo, Command and Result |
| Packet and session logic | `PhoneLink.h` | Validates 20-byte packets; caches eight results; rejects old IDs; returns BUSY during an active preview |
| Preview scheduler | `PhoneLink.h` and `applyMotor()` | Two effect-14 trigger windows; stops on exit, disconnect or timeout |
| iPhone | `CoreBluetoothTransport.swift` and `SmartifyCore` | Connects, subscribes, reads information and matches each command to its Result |
| Compatibility test | `scripts/check_protocol.py` | Generates C++ packets and checks them with the Swift codec |

The UUID suffix is `-E8F2-537E-4F6C-D104768A1214`: service `19B20000`, info `19B20001`, command `19B20002`, result `19B20003`. See the [BLE contract](../ios/Smartify/Docs/Bracelet-BLE-Interface.md) for byte tables and examples.

## Hardware integration tasks

1. Confirm the Nano 33 IoT, NINA version, supply, ERM motor and driver wiring. The current configuration comes from `bracelet@ab53f51`: library 1, effect 14.
2. Measure motor output for the 450 ms schedule. Software issues GO/STOP at 0/150/300/450 ms; record the physical waveform and I2C/radio latency.
3. Select the setup button, GPIO and gesture. Call `enterSetup` from that gesture. An active setup window keeps its original deadline.
4. Add the sensor receiver and alert arbiter. Call `setPriorityAlert(true)` before a household alert takes control of the motor; stop the phone preview and close its BLE session. Call `setPriorityAlert(false)` when the priority alert ends.
5. Restore sensor reception after setup. Enter Normal mode after validating the sensor, subscribing and reading fresh state. Measure the proposed ten-second recovery target. Current firmware stays in Recovering mode with advertising off.
6. Test central/peripheral concurrency before enabling capability bit 0. Bit 1 enables finite preview. Define enrollment and pairing before use beyond the team bench.

## Event journal integration

The [event sync interface](Event-Sync.md) is implemented. Feed verified sensor events into `eventJournal.record` and update receiver state from the real receiver. Its default is unavailable. Test actual node identity/session counters, duplicate delivery, buffer overflow, interrupted sync, board reboot and receiver recovery using the acceptance table in that document. Sync does not activate the motor or extend setup deadlines.

## Integration order

Run the phone-link bench tests, then add the setup gesture and sensor receiver. Measure and agree the vibration patterns before updating the teaching animation. Time synchronization, persistent alarms and daily reminder configuration follow those steps.
