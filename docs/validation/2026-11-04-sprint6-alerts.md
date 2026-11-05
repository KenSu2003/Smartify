# Sprint 6 software validation — November 4, 2026

## Scope

- **SMARTIFY-144:** Verify fire interrupts doorbell playback. Added production-adapter tests for motor timing and event history with the phone connected and disconnected. Physical motor verification remains pending.
- **SMARTIFY-147:** Configure one independent bracelet alarm from iPhone. Implemented time sync, flash storage, set/read/cancel, disconnected playback and clock-reset handling. Battery and overnight timing checks remain pending.
- **SMARTIFY-140:** Doorbell enclosure CAD was already Done. Physical enclosure fabrication and assembly are separate work.

## Automated results

| Check | Result |
| --- | --- |
| `scripts/test_firmware.sh` | 36 host checks passed with AddressSanitizer and UndefinedBehaviorSanitizer |
| `swift test --scratch-path /tmp/smartify-s6-core` | 38 XCTest cases and 16 Swift Testing tests passed |
| Nano 33 IoT UART profile | Build passed |
| Nano 33 IoT SPI / NINA 3 profile | Build passed |
| iPhone simulator build | Build-for-testing passed |
| Bracelet alarm UI | Save, reconnect, cancel and storage-error flows passed |
| Existing bracelet UI | Connection, vibration and saved history flows passed |
| Existing notification controls | All-source controls and muted alarm behavior passed |
| Existing iPhone alarms | Save, edit, disable, restart and delete passed on focused rerun |
| Large text | Alarm and notification screens passed |

The first existing iPhone-alarm edit test timed out while XCTest typed into its label field. The focused rerun passed in 47 seconds; the output is recorded in `ios-alarm-retry.log`.

Tests used the production scheduler and sketch with fake radio, motor and flash boundaries. Simulator tests used Demo mode. They validate software behavior; no physical device was available.

## Review fixes

- Deferred alarm-status notifications during motor playback and removed periodic clock notifications. A stalled-notification test verifies the fire pulse edges remain on time.
- Stopped the outgoing motor before writing a newly due alarm's consumed state to flash.
- Invalidated the clock when forward time sync found an expired alarm but flash cleanup failed. The expired alarm cannot replay after storage recovers.
- Limited failed automatic flash retries to one per second.

Each regression failed before its fix and passed afterward. The final firmware suite covers all four behaviors.

## Physical checks still required

Use [Bracelet wake-up alarm — Hardware acceptance](../Bracelet-Wake-Alarm.md#hardware-acceptance). Confirm battery-powered alarm timing, cancellation, restart, source controls and fire interruption. Repeat fire-over-doorbell with iPhone connected and disconnected, then inspect interrupted/completed history outcomes.

Physical acceptance remains open for both tasks.
