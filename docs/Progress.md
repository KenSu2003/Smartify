# Phone alerts — October 21, 2026

The iPhone app and bracelet firmware now include opt-in ANCS phone alerts. Incoming calls use medium pulses; other shared notifications use short slow pulses. The existing three manual vibration patterns and event sync remain available.

| Area | Implemented |
|---|---|
| Firmware | Encrypted control, one-phone bond storage, ANCS subscription, status and continuous phone mode |
| Alert handling | Call priority, recent-UID deduplication, burst coalescing, removal/disconnect stopping and household-priority hook |
| iPhone | One enable switch, readiness, background connection, restoration and automatic reconnect after opt-in |
| Demo mode | Enable/disable, readiness, background connection and vibration preview |
| Verification | Sanitized host regressions, Swift codecs, simulator UI and Release build; details in [Validation](Validation.md) |

The current Nano build uses 77,836 bytes of flash and 11,672 bytes of global RAM. The existing English interface and colors remain.

Next, run [phone-alert hardware acceptance](Phone-Alerts.md#hardware-acceptance) with the Nano 33 IoT and an iPhone. Verify NINA encryption, notification sharing, locked-phone delivery and physical motor output. Integrate the household receiver and measure radio coexistence before enabling the concurrent-alert capability.

## Earlier integration milestones — October 19, 2026

| Milestone | Result |
|---|---|
| Phone-link core | Packet validation, setup limits, duplicate handling and finite preview scheduler implemented; six sanitizer-tested groups pass |
| Arduino adapter | Nano 33 IoT / DRV2605L integration compiles with pinned dependencies |
| iPhone compatibility | C++ vectors match the Swift codec; 17 Swift tests pass |
| Native app | Eight simulator UI tests and unsigned Release build pass |
| Timing fix | Deferred USB diagnostics; production-adapter regression verifies 0/150/300/450 ms transitions |
| Event sync | Fixed snapshots, 32-record firmware journal, atomic phone history and native status/history views implemented |
| Shared browser demo | iPhone, Android and desktop browser package published with team launchers and instructions |

Current firmware build: 67,060 bytes flash and 9,716 bytes global RAM.

## Design decisions

- Serial `setup` opens the phone window until the physical setup button and GPIO are selected.
- The motor uses the prototype's ERM / library 1 / effect 14 configuration. Physical timing is a bench measurement.
- Setup exits to Recovering mode with advertising off. The sensor receiver is the next firmware integration.
- Real connection and vibration commands run in the native iPhone app. Browser demos use simulated state.

Development branches: `feat/iphone-bracelet-link` and `feat/shared-platform-demo`. See [hardware integration tasks](Hardware-Handoff.md) and [validation](Validation.md) for the next steps.
