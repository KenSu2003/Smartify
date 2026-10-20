# Alarms and phone notifications

## Design

Add an Alarms tab and Settings → Notifications. Keep Home focused on bracelet status and recent events. Preserve the native dark palette, English copy, Dynamic Type and Welcome credits.

- iOS 26 and later: schedule system alarms with AlarmKit. Earlier iOS versions show the version requirement. Support one-time, daily and weekday alarms, labels, enable/disable, editing and deletion.
- Store alarm preferences locally. Read scheduled state from AlarmKit when the app opens. Schedule before showing an alarm as enabled; surface permission, storage and scheduling failures.
- Request one existing medium vibration when an alarm changes to alerting while Smartify is active and its bracelet is ready. Do not queue missed vibrations. iPhone alarms continue through the system while Smartify is closed.
- Request notification permission on user action. Notify for newly saved bracelet events at most 30 seconds old. Re-sync and older history produce no notifications. Demo notifications include “Demo” in their titles. Tapping an event notification opens History.
- Other apps' notifications use ANCS on the bracelet. The current setup-only firmware has no ANCS client or persistent paired connection. Expose this status and a clearly labeled notification vibration preview; document the firmware interface and hardware acceptance work. Do not present preview as live forwarding.

## Implementation plan

1. Core policy and tests: alarm records and validation, daily/weekday next time, an active-session vibration gate, and new-event notification filtering. Verify stale, duplicate, permission and background boundaries.
2. Native services: AlarmKit scheduling and reconciliation, atomic local persistence, UserNotifications authorization and delivery, event sync callback and notification navigation.
3. Native UI: Alarms list/editor, notification preferences and phone-to-bracelet setup details. Add UI tests for scheduling, cancellation, persistence, previews and existing connection/history flows.
4. Verification and delivery: run the core suite, simulator UI suite and signed build; inspect normal and large text screenshots; review the change, update docs, install on iPhone and push the existing development branch.

## Acceptance boundaries

Phone notification forwarding requires encrypted pairing, service discovery, ANCS subscription, category filtering, duplicate suppression, priority handling and reconnection on the Nano 33 IoT. Verify the pinned ArduinoBLE/NINA stack before changing the receiver's radio modes. Hardware tests cover calls, messages, notification permission changes, phone locking, reconnection and household-alert priority.

## Progress

- Context and Apple API inspection complete. Existing firmware uses a 30-second idle / 60-second total setup session; the app disconnects on background. Keep this behavior while the hardware's continuous connection path is unverified.
- Implemented AlarmKit scheduling, saved alarm records, edit recovery, notification permission and fresh-event delivery.
- Added Alarms and notification settings using the existing native colors and typography.
- Code review fixes cover interrupted edits, notification opt-out during delivery, test-alarm timing after permission and main-actor navigation.
- Passed 24 core tests and three physical iPhone 16 tests in Demo mode. Installation retained the original three events; test alarms were removed.
- Updated the Sprint 4 progress report and the firmware handoff for ANCS pairing and continuous phone connections.
- Simulator regression: 20 cases passed in the full run; the remaining large-text case passed after its test scrolled the switch clear of the navigation bar. Release iPhone build passed.
