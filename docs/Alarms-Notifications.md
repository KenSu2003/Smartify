# Alarms and notifications

## iPhone alarms

Open **Alarms** and tap **+**. Set the time, label, repeat schedule and **Bracelet vibration**, then tap **Save**. Allow alarm access when iOS asks. The app supports one-time, daily and weekday schedules, with up to 20 saved alarms. Use the switch to disable an alarm; open it to edit or delete it.

AlarmKit runs alarms on iOS 26 and later. The app keeps its iOS 17 minimum; earlier versions show the alarm version requirement. Alarm access and notification access are separate permissions.

**Test alarm in 10 seconds** creates a one-time system alarm after authorization. Stop it with the system controls or **Stop alarm** in Smartify. Delete the test row afterward.

With Smartify open and the bracelet connected, a Smartify iPhone alarm with **Bracelet vibration** enabled sends one vibration request when it starts ringing. If a sync or another Bluetooth operation is in progress, Smartify waits for the channel to become available. It sends the request only while the alarm is still ringing. Stopping the alarm, turning off its bracelet vibration, disconnecting the bracelet, or leaving the app clears the pending request.

Bracelets with the alert settings interface receive alarm command 7. Older bracelets use the vibration preview command.

With Phone alerts enabled, Smartify keeps the paired Bluetooth connection in the background. Other setup sessions disconnect on backgrounding. iPhone alarms continue through AlarmKit. The separate **Bracelet alarm** section saves one one-time alarm on the bracelet. See [Bracelet-Wake-Alarm.md](Bracelet-Wake-Alarm.md) for setup, clock reset behavior and hardware checks.

Saved alarms use `alarms.json`. An atomic `alarm-change.json` journal preserves an interrupted edit. On restart, an uncommitted change rolls back the system schedule; an expired fixed-time alarm is canceled instead of rescheduled. A committed change keeps the saved schedule. The list reconciles enabled state against AlarmKit.

## Smartify event notifications

Open **Home → Settings → Notifications**. Enable **Event alerts**, or use **Send test notification** to enable alerts, request permission and schedule a test five seconds later. Tapping a notification opens History. Disabling **Event alerts** cancels pending event and test notifications.

With event alerts enabled and notification access allowed, a new event produces a notification after the app saves a completed sync. Its age must be from zero through 30 seconds. Future-dated events, older events and event IDs already in that device's history do not notify. Demo event titles begin with **Demo**. The test notification is separate from event history.

Current sync runs while Smartify is open. Continuous background household alerts require the receiver and radio integration described in [Hardware-Handoff.md](Hardware-Handoff.md).

## Calls, messages and other apps

Enable **Phone alerts** in **Calls & app notifications**. The paired bracelet receives ANCS notifications directly from the iPhone. Incoming calls use one-second pulses with one-second gaps. Other shared notifications use a single 250 ms pulse. The firmware filters duplicates, coalesces bursts and gives household alerts priority.

See [Phone-Alerts.md](Phone-Alerts.md) for setup, packet layouts and dependency support.

## Alarm regression tests

Run `sh apps/ios/test_phone_alarm_sync.sh` on macOS to check vibration requests during sync, cancellation, and repeat delivery. In Xcode, run `testPhoneAlarmWaitsForEventSync` on an iOS 26 or later simulator with alarm access enabled for Smartify. The test schedules a system alarm during a simulated bracelet sync.

## Hardware acceptance

Run the [phone-alert test matrix](Phone-Alerts.md#hardware-acceptance) for pairing, notification sharing, locked-phone delivery, reconnects, priority and motor measurements.

## API references

- [AlarmKit scheduling](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
- [Local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
- [ANCS introduction](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Introduction/Introduction.html)
- [ANCS specification](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html)
