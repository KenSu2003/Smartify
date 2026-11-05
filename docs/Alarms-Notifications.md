# Alarms and notifications

## iPhone alarms

Open **Alarms** and tap **+**. Set the time, label, repeat schedule and **Bracelet vibration**, then tap **Save**. Allow alarm access when iOS asks. The app supports one-time, daily and weekday schedules, with up to 20 saved alarms. Use the switch to disable an alarm; open it to edit or delete it.

AlarmKit runs alarms on iOS 26 and later. The app keeps its iOS 17 minimum; earlier versions show the alarm version requirement. Alarm access and notification access are separate permissions.

**Test alarm in 10 seconds** creates a one-time system alarm after authorization. Stop it with the system controls or **Stop alarm** in Smartify. Delete the test row afterward.

A foreground alarm with **Bracelet vibration** enabled requests one vibration when an observed armed alarm starts ringing and the bracelet is connected and ready. It uses the existing preview command: medium for five seconds on pattern version 2, or the short doorbell preview on version 1. The request uses the existing result/timeout handling. A busy or disconnected bracelet is skipped; reopening an already ringing alarm does not replay its vibration.

With Phone alerts enabled, Smartify keeps the paired Bluetooth connection in the background. Other setup sessions disconnect on backgrounding. iPhone alarms continue through AlarmKit. The separate **Bracelet alarm** section saves one one-time alarm on the bracelet. See [Bracelet-Wake-Alarm.md](Bracelet-Wake-Alarm.md) for setup, clock reset behavior and hardware checks.

Saved alarms use `alarms.json`. An atomic `alarm-change.json` journal preserves an interrupted edit. On restart, an uncommitted change rolls back the system schedule; an expired fixed-time alarm is canceled instead of rescheduled. A committed change keeps the saved schedule. The list reconciles enabled state against AlarmKit.

## Smartify event notifications

Open **Home → Settings → Notifications**. Enable **Event alerts**, or use **Send test notification** to enable alerts, request permission and schedule a test five seconds later. Tapping a notification opens History. Disabling **Event alerts** cancels pending event and test notifications.

With event alerts enabled and notification access allowed, a new event produces a notification after the app saves a completed sync. Its age must be from zero through 30 seconds. Future-dated events, older events and event IDs already in that device's history do not notify. Demo event titles begin with **Demo**. The test notification is separate from event history.

Current sync runs while Smartify is open. Continuous background household alerts require the receiver and radio integration described in [Hardware-Handoff.md](Hardware-Handoff.md).

## Calls, messages and other apps

Enable **Phone alerts** in **Calls & app notifications**. The paired bracelet receives ANCS notifications directly from the iPhone. Incoming calls use medium pulses; other shared notifications use short slow pulses. The firmware filters duplicates, coalesces bursts and gives household alerts priority.

See [Phone-Alerts.md](Phone-Alerts.md) for setup, packet layouts and dependency support.

## Hardware acceptance

Run the [phone-alert test matrix](Phone-Alerts.md#hardware-acceptance) for pairing, notification sharing, locked-phone delivery, reconnects, priority and motor measurements.

## API references

- [AlarmKit scheduling](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
- [Local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
- [ANCS introduction](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Introduction/Introduction.html)
- [ANCS specification](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html)
