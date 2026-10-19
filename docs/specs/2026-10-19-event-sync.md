# Event and status synchronization

## Outcome

Keep the English iPhone design and add automatic status/history reads after connection. Preserve existing preview commands and the shared browser demo. The firmware exposes an ingestion API for the future sensor receiver. The current board reports receiver unavailable until that receiver is integrated.

## Protocol

Use the existing service with three optional characteristics: suffix 0004 Control (write with response), 0005 Snapshot (read), 0006 Event (read), under UUID prefix 19B2 and suffix -E8F2-537E-4F6C-D104768A1214. Existing DeviceInfo and preview packets stay unchanged. All new packets are exactly 20 bytes, little-endian.

Control: version u8=1, operation u8 (1 begin, 2 select), snapshot ID u32 nonzero, expected boot session u64, event sequence u32 (zero for begin), reserved u16=0. Begin freezes the current records and receiver state. Select exposes one sequence from that snapshot. Invalid requests clear both response values. A disconnect clears the snapshot. Writes use a 21-byte variable buffer to detect wrong lengths.

Snapshot: version u8=1, receiver u8 (0 unavailable, 1 recovering, 2 ready, 3 offline), snapshot ID u32, boot session u64, count u8 (0..32), flags u8 (bit 0: older events overwritten; bit 1: sequence exhausted), newest sequence u32. Oldest is newest-count+1. Empty means count=newest=0. Snapshot ID and boot must match the request.

Event: version u8=1, kind u8 (1 doorbell, 2 smoke, 3 sound), outcome u8 (0 received, 1 vibration started, 2 interrupted), reserved u8=0, sequence u32, source ID u32, age in seconds at snapshot capture u32, source event ID u32. All identifiers are nonzero. Vibration started means a motor command was issued, not measured motor output. Event dates are approximate, anchored to phone receipt time; no clock synchronization is assumed.

## Firmware

Keep 32 events in a RAM ring and a separate frozen snapshot. Deduplicate (source ID, source boot, source event ID) within retained events. Reject invalid inputs and never wrap event sequence IDs. Extend millis to monotonic 64-bit elapsed time from the main loop. No allocation, flash writes, motor activation, or sensor discovery is added by synchronization. Setup deadlines remain unchanged. The receiver supplies verified events and receiver status through the documented API.

## iPhone

Discover the optional characteristics. Missing all three means older firmware: keep connection and preview working and show sync unavailable. A partial interface is an error. Serialize begin/write-ack/header-read, then select/write-ack/event-read for each record. Use a 3-second operation deadline and 20-second whole-sync deadline. Discard incomplete snapshots; disconnect after timeout or invalid synchronization data so late callbacks cannot enter a later transaction.

Validate all records before merging. Key stored events by bracelet source ID, bracelet boot session and sequence. Keep the newest 200 records per bracelet, up to 8 bracelets; use atomic JSON storage in Application Support. Separate simulation storage from hardware storage. Preserve existing event dates on repeated sync. Keep earlier records through bracelet reboot and show a history-gap message when a reconnect misses events or the boot changes. Disk failure must not mark a snapshot as saved. Store failures remain visible.

Sync once after connection and on the existing Refresh action. Do not repeatedly poll or send vibration automatically. The homepage shows receiver status separately from phone connection, the last successful sync and three recent events. A sheet shows saved history. Disconnection shows saved status with its sync time, never a live-ready claim. Native accessibility sizes and Reduce Motion continue to apply.

## Verification

Test ring overflow, deduplication, invalid control, frozen snapshots, disconnect, timer wrap, codec validation, exact sequence membership, repeated sync, device/boot isolation, interrupted sync, storage round-trip/failure and old firmware. Compare generated C++ vectors with the Swift decoder. Run the firmware adapter timing regression, Arduino compile, Swift suite, iPhone build and native simulator flows. Do not render the Explorer or local browser demo. Physical BLE callbacks, timing, receiver integration, motor output and power-cycle behavior are hardware acceptance work.
