# ANCS phone alerts implementation plan

## Goal and design

Receive iPhone calls and other shared notifications directly on the screenless bracelet. Keep the current English SwiftUI design. Use the existing motor patterns, preserve household-alert priority, suppress repeated notifications, and retain the bounded setup flow for older firmware.

The Nano 33 IoT adapter keeps ArduinoBLE 1.4.1 and adds a single-phone bond stored with FlashStorage 1.0.0. Pairing opens only during explicit USB setup on an unbonded bracelet. Notification mode remains active after setup and resumes advertising after a disconnect or reboot. The iPhone opts into ANCS after the user enables Phone alerts; it keeps that connection in the background. Actual NINA encryption, ANCS sharing, locked-phone delivery and receiver concurrency require the board.

## Interfaces and rules

- DeviceInfo capability bit 2 means the phone-alert interface exists; mode 4 means phone-alert mode. Bit 0 remains clear until sensor concurrency is measured.
- `19B20007` is a 20-byte read/notify status. `19B20008` accepts an encrypted 20-byte enable/disable write: version 1, enabled 0/1, remaining bytes zero.
- Status: version, state, enabled, encrypted, accepted count (u32), suppressed count (u32), eight reserved zero bytes. States: off 0, pairing 1, discovering 2, ready 3, unavailable 4, storage error 5.
- Parse exact 8-byte ANCS Notification Source records. Incoming calls use medium for five seconds; other categories use slow for 1.2 seconds. Removed notifications stop their active vibration. Modified, Silent and PreExisting events do not start vibration.
- Retain the most recent 128 notification UIDs per connection, including ignored and removed records. Replace the oldest entry when full. Coalesce ordinary alerts within five seconds. Calls preempt ordinary alerts and previews. Household priority suppresses all phone alerts and clears playback. Nothing queues for later replay.
- Keep notification text and contact names off the bracelet and its history. Status reports counts and readiness only.
- Bond writes occur outside active motor playback. Corrupt or incomplete bonds are rejected. USB `forget` clears the bond and disables phone alerts; initial setup remains explicit.

## Tasks

1. Write failing host tests for notification parsing, UID reuse/duplicates, capacity, wraparound timing, call removal, coalescing and priority. Implement a fixed-storage notification engine and bond-record validation. Run sanitized host tests.
2. Extend PhoneLink with phone mode and external motor arbitration. Implement the ArduinoBLE ANCS adapter, encrypted control, status, deferred bond persistence, service-change recovery and reconnect advertising. Exercise the production adapter through fake BLE and storage, then compile the pinned Nano profile.
3. Add Swift status codecs and tests. Extend transport, simulation and store for opt-in, ANCS authorization, status, background connections and reconnection. Replace the setup-only phone page with one toggle, readiness text and the existing preview. Test unsupported firmware, enable/disable, background retention and normal workflows.
4. Run firmware and Swift suites, iPhone simulator UI and Release build. Review the complete change, inspect changed native screens at normal/large text, update handoff/build/validation docs, and push the existing development branch.

## Review focus

- Disconnect or Service Changed during discovery must not retain stale characteristic handles or replay old records.
- Initial subscription may deliver notifications before its response; callbacks must already be installed.
- A removed call, disabled feature or household priority must stop its phone vibration promptly.
- Reject malformed status/control packets and unencrypted control; save failures must remain visible.
- Background/reconnect behavior must apply only to a phone opted into notifications; Demo mode stays separate.

## Execution record

- Baseline firmware host tests passed. Existing branch: feat/shared-platform-demo. Keep the user's uncommitted Xcode signing/formatting change separate.
- Stack audit: pinned source provides setPairable, paired, IRK/LTK callbacks, connected-peer discovery and BLEUpdated subscription callbacks. ArduinoBLE 2.x requires NINA 3.x; retain 1.4.1 for the current radio stack.

- Core parser/bond tests and production adapter tests pass. Discovery defers motor output until the blocking subscription returns; a regression reproduces early Notification Source delivery.
- Swift status/control codecs and phone-mode compatibility pass. The simulator app builds. Full native UI regression passed: 23 tests.

- Review fix: replace saturation with a rolling 128-UID window. Regression covers 512 PreExisting records followed by a new call. Cost: a duplicate older than the retained window is treated as a new Added record.
- Review fix: use pinned ATT nonpolling connection/encryption queries for the actual peer handle; snapshot callback data. A nested-notification fake reproduced call loss with BLE.paired and passes with the new path.
- Review fix: detach obsolete handlers and gate records to the current source/subscription; use nonpolling generation checks. A Service Changed/discovery regression reproduced stale-source playback and now passes.
- UI regression was interrupted by overnight sleep/testmanagerd timeouts. Restarted the dedicated simulator; rerun with sleep prevention.
- Motor-init failure now rejects enable controls and the app shows Vibration unavailable. Host regression reproduced the previous accepted enable and passes with the guard.

- The phone-toggle UI test now targets the switch control. Enable, background retention and disable pass; the earlier row-center tap did not toggle the control.
- Reserved ANCS flag bits are rejected; the new malformed-record regression passes.

- Final verification: sanitized firmware suites, both C++/Swift wire fixtures, 26 Swift core tests, 23 simulator UI tests, Nano profile and iPhone Release build passed. Standard and maximum Dynamic Type captures inspected. Physical ANCS, radio and motor checks are listed in Phone-Alerts.md.
