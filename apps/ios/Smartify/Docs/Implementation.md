# iPhone architecture

The app connects to a screenless Smartify bracelet, reads DeviceInfo and sends one finite vibration request. The English UI uses smoked black, platinum silver and moon white.

## Components

- `SmartifyCore`: validates 20-byte packets, tracks preview and sync transactions, and merges saved events.
- `CoreBluetoothTransport`: scans, connects, subscribes to Result, reads DeviceInfo and syncs event snapshots on the main queue.
- `BraceletStore`: exposes connection, sync and saved-history state and enables one pending preview at a time.
- SwiftUI views: Home shows connection and recent events; History shows saved records; Alarms manages iPhone schedules; Bracelet owns connection, sync and vibration controls.
- Device details: device metadata and the offline 3D explorer, reached from Bracelet.
- `FindSignalView`: local sample playback, reached from Bracelet and labeled **Simulated signal**.
- `WelcomeView`: first-launch introduction with developer credits and a Settings replay.
- `Resources/Explorer`: local 3D model, wiring and prototype-photo comparison. Native screens handle BLE commands.
- `MockBraceletTransport`: Debug simulation selected in Settings and marked by a simulation banner.

The app targets iOS 17+ and uses SwiftUI, Core Bluetooth, Foundation, WebKit and UserNotifications, with AlarmKit on iOS 26+. It scans service `19B20000-E8F2-537E-4F6C-D104768A1214`. A validated DeviceInfo and active Result subscription enable **Test vibration**.

The transaction matches operation and request ID. It expires after three seconds and clears on disconnect or app backgrounding. A new manual tap starts a new request. Firmware BUSY, invalid packets, missing characteristics and Bluetooth permission errors produce recovery messages.

**Sync now** reads saved receiver status and events. Firmware without event sync uses **Refresh** for DeviceInfo. Home and History retain saved records offline and label the receiver report **Last known status**.

Find signal owns its sample values and playback state. Source and scenario changes restart playback; timeline dragging pauses it. Signal loss clears the reading. Leaving the page or making the app inactive pauses playback. It has no Bluetooth, location or event-storage dependency.

Welcome persists completion when **Get started** is tapped. Later launches open Home; **Settings → Show welcome** replays the screen and returns to Settings.

The screens reuse `Theme.swift` colors, `Atmosphere`, `PrimaryAction`, system text styles and SF Symbols. Alarms and Notifications use native lists and forms with the same dark surfaces and system typography. The signal dial and welcome rings use the existing silver and moon colors. Large text switches the scenario control to a menu; Reduce Motion disables the welcome transition and signal-dial animation.

The phone team owns these screens, iPhone schedules, local notifications and local playback. The firmware and hardware teams own sensor integration and physical acceptance. Independent bracelet alarm scheduling and live household sensor status remain planned. See the [BLE contract](Bracelet-BLE-Interface.md), [current validation](../../../../docs/Validation.md) and [hardware handoff](../../../../docs/Hardware-Handoff.md).

## Alarm and notification services

`AlarmStore` schedules system alarms on iOS 26+, persists records with an edit journal and reconciles enabled state with AlarmKit. On earlier versions, Alarms shows the version requirement. A foreground transition from an observed armed alarm to an alert requests one bracelet vibration when enabled. Reopening an already ringing alarm does not replay it. Backgrounding disconnects the bracelet; the iPhone alarm continues through AlarmKit.

`NotificationStore` handles local notification permission, fresh-event delivery and History navigation. `BraceletStore` calls it only after saving a completed sync. The policy selects event IDs absent from that device's saved history with an age from zero through 30 seconds. Event alerts must be enabled and notification access allowed. Demo notifications are labeled.

`AlertPolicy` keeps date, deduplication and vibration-transition rules in the testable core module. Calls and other apps' notifications still need ANCS firmware integration. The [feature guide](../../../../docs/Alarms-Notifications.md) describes lifecycle behavior and the hardware work.
