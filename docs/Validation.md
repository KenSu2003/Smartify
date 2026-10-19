# iPhone and firmware validation — October 18, 2026

Software builds and automated tests passed. Physical installation, radio behavior and motor measurements are the next integration step.

## Results

| Check | Result |
|---|---|
| C++ tests with AddressSanitizer and UndefinedBehaviorSanitizer | 6 core groups and 1 production-adapter timing regression passed |
| C++ packet vectors checked by Swift | DeviceInfo, command, accepted, duplicate, busy and disconnect packets match |
| Swift package | 8 tests passed |
| Nano 33 IoT build with pinned dependencies | Passed; 65,212 bytes flash and 7,920 bytes global RAM |
| iPhone Release SDK build with signing disabled | Passed |
| Native simulator UI tests | 5 tests passed |
| Code review | USB logging timing issue fixed; see [review](Review.md) |

The adapter regression runs the production sketch with a stalled USB sink. GO/STOP calls occur at 0/150/300/450 ms, and disconnect stops the preview before logging.

Core tests cover scheduler boundaries, late ticks, millis rollover, setup deadlines, repeated setup entry, invalid packets, zero IDs, duplicates, cache eviction, old IDs, BUSY results, disconnect, alert preemption and unavailable motor hardware. The protocol check generates packets with the C++ controller and reads them with the Swift implementation. Native UI tests use the Debug simulated transport.

Toolchain: Xcode 27.1 (27A9275), Swift 6.4, iPhoneOS SDK 27.1, iOS 27.0 simulator, Arduino SAMD 1.8.14, ArduinoBLE 1.4.1, Adafruit DRV2605 1.2.4 and BusIO 1.17.4. Build output goes to `/tmp` because Desktop file-provider metadata interfered with ad-hoc signing.

## Next checks and implementation work

- Install a signed app on an iPhone and flash the matching bracelet firmware. Run the [bench matrix](Bench-Guide.md).
- Measure the motor waveform, intensity, I2C failures and disconnect-to-stop latency. An OK Result confirms command acceptance; the physical measurement confirms output.
- Replace serial setup with the agreed button and GPIO.
- Add the household sensor receiver and measure recovery and radio concurrency. Current firmware ends setup in Recovering mode with advertising off and capability bit 0 clear.
- Test the explorer in WKWebView and complete VoiceOver checks. Explorer validation so far covers source files and packaged assets.
- Define device enrollment and pairing for use beyond the team bench.

Commands are in the root and iPhone READMEs. Build logs and xcresult files are stored locally in `/tmp`.
