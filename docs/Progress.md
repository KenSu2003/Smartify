# Bracelet alert settings and Welcome — October 21, 2026

The iPhone app has independent switches for incoming calls, each discovered app, doorbell, sound, fire and Smartify alarm vibrations. It discovers app names through the bracelet, saves preferences per device, retains offline edits and waits for firmware confirmation before showing Saved. Demo mode includes Messages, WhatsApp and Mail.

The unified firmware filters sources before vibration, stops a muted source during playback, and stores preferences in two checksummed slots tied to the paired phone. It retains the existing vibration patterns, household priority, event sync and notification deduplication.

Scan, connect, Welcome and playback use compact text/icon actions. Notification tests and settings use native grouped rows.

Welcome appears for 2.5 seconds on launch and background return. Current tabs, sheets and editors remain open. VoiceOver waits for Continue; Reduce Motion hides the meteor animation.

Alarm edits now replace scheduled alarms correctly and recover interrupted saves. An unchanged save preserves the existing scheduled alarm.

The battery-powered standalone prototype supports connection and vibration tests. Source filtering needs the unified firmware and the [hardware acceptance checks](Phone-Alerts.md#hardware-acceptance). See [Validation](Validation.md) for measured software and device results.

## Earlier phone alerts — October 21, 2026

The iPhone app and bracelet firmware now include opt-in ANCS phone alerts. Incoming calls use medium pulses; other shared notifications use short slow pulses. The existing three manual vibration patterns and event sync remain available.

| Area | Implemented |
|---|---|
| Firmware | Encrypted control, one-phone bond storage, ANCS subscription, status and continuous phone mode |
| Alert handling | Call priority, recent-UID deduplication, burst coalescing, removal/disconnect stopping and household-priority hook |
| iPhone | One enable switch, readiness, background connection, restoration and automatic reconnect after opt-in |
| Demo mode | Enable/disable, readiness, background connection and vibration preview |
| Verification | Sanitized host regressions, Swift codecs, simulator UI and Release build; details in [Validation](Validation.md) |

That Nano build used 77,836 bytes of flash and 11,672 bytes of global RAM. The existing English interface and colors remain.

Next, run [phone-alert hardware acceptance](Phone-Alerts.md#hardware-acceptance) with the Nano 33 IoT and an iPhone. Verify NINA encryption, notification sharing, locked-phone delivery and physical motor output. Verify the integrated household receiver and measure radio coexistence before enabling the concurrent-alert capability.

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

Build at this milestone: 67,060 bytes flash and 9,716 bytes global RAM.

## Design decisions

- Serial `setup` opens the phone window until the physical setup button and GPIO are selected.
- The motor uses the prototype's ERM / library 1 / effect 14 configuration. Physical timing is a bench measurement.
- Setup exits to Recovering mode with advertising off. The unified firmware includes the sensor receiver; physical radio coexistence is pending.
- Real connection and vibration commands run in the native iPhone app. Browser demos use simulated state.

Development branches: `feat/iphone-bracelet-link` and `feat/shared-platform-demo`. See [hardware integration tasks](Hardware-Handoff.md) and [validation](Validation.md) for the next steps.
