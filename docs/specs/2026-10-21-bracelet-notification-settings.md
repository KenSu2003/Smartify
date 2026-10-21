# Bracelet notification settings and Welcome

## Purpose

Let users choose which alerts vibrate their bracelet: incoming calls, individual apps, doorbell, sound, fire and Smartify alarms. Keep the existing English interface, smoked-black background, platinum-silver surfaces and moon-white accents.

## Bracelet alerts page

Open **Home → Settings → Bracelet alerts**. Provide the same page from **Bracelet → Device details**.

The page contains five groups:

1. **Phone alerts**: the existing master switch and notification-sharing status.
2. **Incoming calls**: one switch, independent of app-notification rules.
3. **Home alerts**: separate switches for Doorbell, Sound alerts and Fire alerts.
4. **Alarms**: a Smartify alarms switch for bracelet vibration.
5. **Apps**: an alphabetical list of discovered app names, each with one switch. Add search when the list exceeds eight apps.

Keep iPhone event-notification controls in Notifications. Bracelet alerts controls vibration on the bracelet. Muted household detections still appear in event history.

Defaults preserve current behavior: phone forwarding remains opt-in; once enabled, incoming calls and newly discovered apps are allowed. Users change only the sources they want to silence. Turning off an app affects bracelet vibration; it does not change the app's notification settings on iPhone.

## Discover apps automatically

The bracelet reads ANCS AppIdentifier for notifications it receives. It requests the display name once per app per ANCS session. It forwards app identity and display name to Smartify through an authenticated Bluetooth metadata interface. Smartify merges this catalog into its local list.

Apps appear after their notifications reach the bracelet. The list represents observed notification sources. The empty state reads **Apps appear here when they send a notification.** Demo mode supplies sample entries for Messages, WhatsApp and Mail.

Retrieve app identity and display name only. Notification titles, message bodies and sender names remain outside this feature. Resolve incoming calls from the ANCS IncomingCall category immediately, without waiting for an app-name lookup.

## Store and apply choices

Smartify retains desired choices separately for each bracelet. The bracelet persists call, app and household/alarm preferences with its paired-phone settings. The bracelet applies the filter before starting notification vibration, including while Smartify is in the background.

An online switch change shows **Saving…** until firmware confirms persistence. A Bluetooth write acknowledgement alone does not mark the setting saved. Failed saves show **Couldn't save. Try again.** An offline edit shows **Waiting for bracelet** and synchronizes when that same compatible bracelet reconnects.

Incoming calls use the call switch. All other notifications use the source app's switch. Turning off a source cancels its active vibration and queued playback. Existing household priority, duplicate suppression, notification removal and burst coalescing remain active. Re-enabling a source applies to new notifications; previously suppressed notifications are not replayed.

Persist user preferences across restarts. Clear ANCS notification UIDs and in-flight attribute requests at each session boundary. Resolve new notifications against their current-session app identifier. Firmware catalog and policy storage have explicit bounds; the implementation must reject a full policy store without reporting the edit as saved.

## Compatibility

Add an optional, versioned Bluetooth policy interface alongside the current phone-alert service. Preserve the existing DeviceInfo, vibration, event-sync and master-switch packets. New apps detect the complete policy interface before enabling real per-app changes. Older apps retain their current connection and master-switch behavior.

The standalone battery-powered prototype continues to support connection and vibration tests. Its notification settings page shows **Firmware update required**. Demo mode supports the full settings flow. Real notification filtering requires the matching unified bracelet firmware; hardware installation stays separate while the user keeps the current battery-powered prototype.

## Welcome on app entry

Show the existing Smartify Welcome artwork and developer credits on each launch and each return from the background. Display it for 1.5 seconds, then automatically reveal the current page. A tap can skip it immediately. Keep the current tab and open detail or settings page.

Temporary inactive states, such as Bluetooth permission dialogs or Control Center, do not trigger another Welcome. Notification taps retain their destination and open History after Welcome. Settings → Show welcome remains available for manual replay.

Use a static presentation when Reduce Motion is enabled. With VoiceOver active, keep a **Continue** button so the introduction can finish reading before dismissal. Welcome does not pause Bluetooth handling, change notification preferences or interrupt a scheduled alarm.

## Compact actions

Home Connect, Bracelet Scan and nearby-device Connect use compact native text and icon actions. Welcome uses a centered text and arrow action. Find signal uses compact playback controls. Other actions use native grouped rows and toolbar buttons, following the iPhone Watch app interaction style. Each control retains at least a 44-point touch target.

## Validation

- Firmware: allowed and blocked apps, independent call control, removal during lookup, source disabled during vibration, queue bounds, persistence failure, reboot, disconnect, malformed or fragmented metadata, duplicate notifications and household priority.
- Shared protocol: Swift and firmware use identical metadata and policy fixtures; reject incomplete, mismatched and stale transactions.
- Native app: discovered list, search, per-bracelet persistence, offline edits, firmware acknowledgement, unsupported prototype, Demo mode and large text.
- Welcome: cold launch, background return, permission interruption, preserved navigation, notification destination, automatic dismissal, manual replay and Reduce Motion.
- Build and integration: sanitized firmware suites, Swift tests, simulator UI, signed iPhone installation and Nano firmware compilation. Test actual ANCS filtering and persistence after the bracelet receives the matching firmware.

## References

- [Apple ANCS specification](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html): app identifiers, display-name requests, fragmented responses and session lifetime.
- [ANCS categories](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Appendix/Appendix.html): IncomingCall and app attributes.
- Existing implementation: `ios/Smartify/App/NotificationsView.swift`, `firmware/SmartifyBracelet/AncsAppFilter.h`, `AncsClient.h`, `PhoneNotifications.h` and `PhoneBondStore.h`.

## Source controls

The user confirmed that all notification sources must be controllable: incoming calls, individual apps, doorbell, environmental sound, fire alerts and Smartify alarm vibrations.

Add independent Doorbell, Sound alerts, Fire alerts and Smartify alarms switches. All default to enabled. Store them with the paired bracelet policy and retain offline edits. Disabling a household source stops its current vibration, removes queued playback and still records detected events in history as skipped or interrupted. Enabling a source never replays old events. Manual Test vibration remains an explicit user action.

Smartify alarm requests require both the alarm's existing vibration choice and the global Smartify alarms switch. Turning off this switch stops an active alarm-originated vibration; it does not stop the iPhone alarm. The standalone prototype keeps local alarm controls; household and phone filtering require the unified firmware.
