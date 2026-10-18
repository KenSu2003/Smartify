# Integration validation — October 18, 2026

Status: compiled/tested software; real board, phone signing and radio/motor integration remain pending. No firmware was flashed. This branch does not contain a household sensor receiver.

## Checks in this implementation session

| Check | Result |
|---|---|
| C++ firmware behavior, AddressSanitizer + UndefinedBehaviorSanitizer | 6 core behavior groups + 1 production-adapter timing regression passed |
| Executed C++ vectors against Swift codec/transaction | Passed; actual device-info, command, accepted, duplicate, busy and disconnect packets agree |
| Full Swift package | 8 tests passed |
| Clean Arduino profile build | Passed: Nano 33 IoT; 65,212 bytes flash, 7,920 bytes global RAM |
| iPhone Release SDK build, signing disabled | Passed |
| Native simulator complete-flow UI tests | Passed: 5 tests, 0 failures |
| Final fresh-context code review | Completed; Important USB timing finding fixed with RED→GREEN regression; see Review.md |

The final adapter regression executes the production sketch against a deliberately stalled USB sink, verifying 0/150/300/450ms transitions and stop-before-logging on disconnect. This caught and fixed a real adapter issue that pure timing tests missed.

The host tests cover 0/149/150/299/300/449/450ms boundaries, delayed ticks, millis rollover, two setup deadlines, no re-entry extension, malformed packets, zero IDs, duplicate suppression, cache eviction, old-ID rejection, BUSY caching, disconnect, higher-priority cancellation and driver-unavailable capability. A failing API-skeleton run preceded implementation. A driver-unavailable regression failed before allowing read-only setup without motor support.

The compatibility check runs the actual firmware controller to emit vectors, requires byte-for-byte fixture agreement, then runs the real Swift package. It does not emulate BLE or claim to test physical radio callbacks.

Toolchain: Xcode 27.1 (27A9275), Swift 6.4, iPhoneOS SDK 27.1, iOS 27.0 simulator; Arduino SAMD 1.8.14, ArduinoBLE 1.4.1, Adafruit DRV2605 1.2.4, BusIO 1.17.4. The sketch-profile build installs its pinned dependencies and succeeds independently of globally selected libraries. Builds use /tmp to avoid Desktop file-provider signing metadata.

## Physical and product limits

- Board enumeration found no USB bracelet. The registered physical iPhone was unavailable. No signed installation or real BLE connection was performed.
- Actual motor timing/intensity, electrical configuration, I2C failures and disconnect detection latency need the [bench matrix](Bench-Guide.md). OK means accepted, not completed/perceived.
- Serial-only setup is a temporary bench mechanism pending the actual button/GPIO. Sensor recovery/concurrency require the real receiver and topology experiment; this image explicitly leaves bit0 clear and returns to Recovering/non-advertising.
- Native UI tests use explicit Debug simulation. Release omits the mock transport. No live sensor/battery/alarm data is invented.
- The offline explorer remains a concept. The prior restriction on automating/navigating the local demo or its WKWebView was honored; this session did not open it.
- No deployment bonding/authentication scheme is implemented. This is controlled lab software, not a deployed alert device.

Reproducible commands are in the root README and iPhone README. Full local logs and xcresult are retained outside the repository in /tmp; review evidence is summarized here so teammate builds do not depend on the author's local paths.
