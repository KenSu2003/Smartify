# Alarms and notifications

## iPhone alarms

Open **Alarms** and tap **+**. Set the time, label, repeat schedule and **Bracelet vibration**, then tap **Save**. Allow alarm access when iOS asks. The app supports one-time, daily and weekday schedules, with up to 20 saved alarms. Use the switch to disable an alarm; open it to edit or delete it.

AlarmKit runs alarms on iOS 26 and later. The app keeps its iOS 17 minimum; earlier versions show the alarm version requirement. Alarm access and notification access are separate permissions.

**Test alarm in 10 seconds** creates a one-time system alarm after authorization. Stop it with the system controls or **Stop alarm** in Smartify. Delete the test row afterward.

A foreground alarm with **Bracelet vibration** enabled requests one vibration when an observed armed alarm starts ringing and the bracelet is connected and ready. It uses the existing preview command: medium for five seconds on pattern version 2, or the short doorbell preview on version 1. The request uses the existing result/timeout handling. A busy or disconnected bracelet is skipped; reopening an already ringing alarm does not replay its vibration.

Smartify disconnects the bracelet when the app enters the background; iPhone alarms continue through AlarmKit. Independent bracelet scheduling remains planned and needs a clock and schedule interface in firmware.

Saved alarms use `alarms.json`. An atomic `alarm-change.json` journal preserves an interrupted edit. On restart, an uncommitted change rolls back the system schedule; an expired fixed-time alarm is canceled instead of rescheduled. A committed change keeps the saved schedule. The list reconciles enabled state against AlarmKit.

## Smartify event notifications

Open **Home → Settings → Notifications**. Enable **Event alerts**, or use **Send test notification** to enable alerts, request permission and schedule a test five seconds later. Tapping a notification opens History. Disabling **Event alerts** cancels pending event and test notifications.

With event alerts enabled and notification access allowed, a new event produces a notification after the app saves a completed sync. Its age must be from zero through 30 seconds. Future-dated events, older events and event IDs already in that device's history do not notify. Demo event titles begin with **Demo**. The test notification is separate from event history.

Current sync runs while Smartify is open. Continuous background household alerts require the receiver and radio integration described in [Hardware-Handoff.md](Hardware-Handoff.md).

## Calls, messages and other apps

**Calls & app notifications** shows the bracelet setup status and a vibration preview. Live forwarding is not implemented in this firmware.

The bracelet must receive Apple Notification Center Service (ANCS) messages directly from the iPhone. The Smartify app does not read other apps' notification content.

| Owner | Required work |
|---|---|
| Firmware | Add encrypted pairing and bond storage; discover ANCS on the connected iPhone; subscribe to Notification Source and Service Changed. |
| Firmware | Parse the 8-byte Notification Source record. Handle Added, Modified and Removed separately; ignore PreExisting and Silent events for vibration. |
| Firmware | Deduplicate the 32-bit notification UID within each connection session. Map incoming-call and communication categories to the agreed existing patterns. |
| Firmware | Route notification patterns through the motor arbiter. Household priority alerts interrupt phone previews. Keep motor timing nonblocking during discovery and subscription. |
| Firmware | Add a continuous paired phone mode with reconnect handling. The current setup mode expires after 30 seconds idle or 60 seconds total. |
| iPhone | Once firmware reports ANCS readiness, opt in to `CBConnectPeripheralOptionRequiresANCS`, observe authorization, and replace the setup status with connection state. |
| Team bench | Verify the pinned ArduinoBLE 1.4.1 and NINA firmware support pairing, GATT client operations over the peripheral connection and receiver concurrency. |

Start with category-only vibration. Notification titles, sender names and message bodies are not needed for the screenless prototype. Do not add Control Point/Data Source attribute requests until the product needs notification text.

## Hardware acceptance

1. Pair the intended iPhone and bracelet; confirm notification sharing.
2. Lock the iPhone. Deliver one call and one message. Record one expected vibration for each new notification.
3. Reconnect with old notifications still in Notification Center. Confirm they do not vibrate again.
4. Change notification-sharing permission and verify the reported state and recovery path.
5. Trigger overlapping household and phone alerts. Verify household priority and all three motor rhythms.
6. Disconnect, reboot and reconnect both devices. Check bond retention, duplicate filtering and motor stop behavior.
7. Measure receiver/phone concurrency before changing the concurrent-alert capability bit.

## API references

- [AlarmKit scheduling](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
- [Local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
- [ANCS introduction](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Introduction/Introduction.html)
- [ANCS specification](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html)
