# Raul handoff — implemented phone link and remaining integration

The missing phone service is now implemented in `firmware/SmartifyBracelet`. The English iPhone app in `ios/Smartify` uses the same packets. This is a source/build deliverable, not a claim that Raul's board has been flashed or measured.

## Already supplied

| Component | Location | Behavior |
|---|---|---|
| BLE peripheral | `SmartifyBracelet.ino` | Advertises only during explicit bounded setup; Read DeviceInfo, Write Command, Read+Notify Result |
| Packet/session controller | `PhoneLink.h` | Exact 20-byte validation, version/operation/value/reserved checks, eight cached replies, monotonic request IDs, BUSY, no persistence/replay |
| Preview scheduler | `PhoneLink.h` + `applyMotor()` | Two effect14 trigger windows; no blocking delay loops; stop on exit/disconnect; preserves ERM/library1 baseline |
| iPhone | `App/CoreBluetoothTransport.swift` + `Sources/SmartifyCore` | Subscribe/read handshake, one request pending, application-level result, timeout and lifecycle cleanup |
| Compatibility check | `scripts/check_protocol.py` | Executes actual C++ firmware codec; checks its saved bytes against the real Swift codec and transaction |

UUID suffix is `-E8F2-537E-4F6C-D104768A1214`: service `19B20000`, info `19B20001`, command `19B20002`, result `19B20003`. Full byte tables and examples: [Raul-BLE-Interface.md](../ios/Smartify/Docs/Raul-BLE-Interface.md).

## Decisions to confirm on hardware

1. Confirm Nano 33 IoT / installed NINA firmware, supply, motor type and driver wiring. ERM/library1/effect14 comes from `bracelet@ab53f51`; it is not a newly tuned electrical configuration.
2. Measure the real two-trigger tactile waveform. The finite 450ms software schedule is tested; ROM effect14 duration and I2C/radio latency still need measurement. Adafruit's go/stop setters do not report physical motor movement.
3. Identify the actual physical setup button and its GPIO. Replace serial-only entry with the agreed physical gesture by calling `enterSetup`; do not extend a window already in progress. User-facing app flow must not require serial input once integrated.
4. Integrate the sensor central/alert arbiter. Before an authoritative household alert, call `setPriorityAlert(true)`, apply cancellation and close the phone radio session, then let the real alert sequencer own the motor. `setPriorityAlert(false)` removes the block; it does not restart a preview.
5. Implement and measure transition back to the real sensor receiver. This bench image remains Recovering/non-advertising after setup because there is no receiver to mark ready. Do not label it Normal or set capability bit0 until actual validation/subscription/fresh-state checks succeed. The earlier topology gate and ten-second recovery target remain pending.
6. Agree the controlled enrollment/pairing approach before broader use. Current IDs are not credentials. Keep capability bit1 for finite preview, bit0 clear until demonstrated concurrency.

## Integration order

First run [the joint bench guide](Bench-Guide.md) with the supplied phone-link build. Then integrate the real sensor receiver and physical gesture on a reviewed follow-up branch. Freeze measured pattern mapping before making the concept explorer's teaching animation authoritative. Time synchronization, persistent alarms and richer daily reminders follow that integration; they are not silently implemented by this preview command.

No teammate messages were sent and the original prototype branches were not changed.
