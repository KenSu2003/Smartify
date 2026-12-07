# Smartify for iPhone

An English SwiftUI foundation for the team's screenless bracelet. It preserves the approved smoked-black, platinum-silver and moon-white appearance, an atmospheric Home and the v13 interactive explorer. Native screens own the real Bluetooth connection, validated device information and one finite vibration request.

## Open and run

1. Open `Smartify.xcodeproj` in Xcode. Select the **Smartify** scheme and an iPhone destination. Deployment target: iOS 17 or later; this project was built with Xcode 27.1.
2. For a physical iPhone, select your development team in **Signing & Capabilities** and enable Developer Mode on the phone. Install and test the signed app on your team’s iPhone.
3. Run. Welcome closes automatically after 2.5 seconds; tap to continue sooner. Real-device mode is the default. Open **Bracelet → Scan for bracelet**, select the bracelet, then tap **Test vibration**. Device ID, mode, protocol and pattern version are in **Bracelet → Device details**.
4. Build the [bracelet firmware](../../../firmware/bracelet/README.md) for device information, event sync, and phone alerts.

For development testing, add `--developer-tools` to the Debug scheme’s launch arguments, then open **Home → Settings → Demo mode**. Use `--simulate-bracelet` to start a test directly in simulation. Return to **Bracelet**, scan, connect and test. Debug simulation uses a local mock transport. Release builds use the real BLE transport.

The app accepts bracelet pattern versions 1–3. **Test vibration** sends value 2. On version 3 this plays the paired doorbell rhythm. Use **Home → Settings → Sensor temperature** to set a separate sensor’s heat threshold. The [sensor guide](../../../firmware/sensor_module/README.md) describes pairing, saving and readback.

The standalone prototype appears as **Prototype bracelet**. The app reads its vibration-code characteristic, then sends the one-byte medium command. **Command sent** means the Bluetooth write was acknowledged; check the motor for vibration. Disconnect sends code 0 to stop. Device information, event sync and phone notifications require the unified firmware. Saved history is retained and returns after the prototype disconnects.

Home shows connection status and recent events. History contains the complete saved record. Alarms manages iPhone schedules and one independent bracelet alarm. Bracelet contains connection, sync and vibration controls.

The 3D model is hidden from everyday navigation. For a development demo, add `--developer-tools` to the Debug scheme’s launch arguments, then open **Home → Settings → Bracelet model**. Rotation, component focus, wiring and prototype-photo comparison remain available.

With `--developer-tools`, **Bracelet → Find signal** plays sample signal data for three alert sources. Choose Approach, Move away or Signal loss, drag the timeline, and pause or resume playback. The page is labeled **Simulated signal**. It uses local sample values and leaves device commands and event history unchanged. Playback pauses when the page closes or the app enters the background.

Welcome appears on launch and each return from the background, then closes after 2.5 seconds. The current page and open editors remain in place. VoiceOver uses **Continue**; Reduce Motion keeps the galaxy still. **Home → Settings → Show welcome** opens a replay that closes when tapped.

Drag the model to rotate it and pinch to zoom. A gesture that starts on the model stays with the model when a finger crosses its edge. Scroll from the text or controls below the model. Tap **Done** to close the explorer.

## Implementation status

- Implemented: service-filtered discovery; explicit selection; connection/discovery timeout; characteristic validation; standalone prototype vibration commands; notification subscription; DeviceInfo read/refresh; one serialized PREVIEW write; correlated Result; timeout/disconnect/radio cleanup; paired ANCS opt-in, background connection and restoration; explicit development simulation.
- Matching bench firmware supplied: phone service, bounded setup, finite trigger scheduler, duplicate suppression and cancellation. Pending: physical motor measurement, real-radio validation, physical setup gesture and household sensor recovery. Measure motor output during the joint bench test.
- Receiver status snapshots and retained events sync after connection and on **Sync now**. Firmware without event sync shows **Refresh** for device information. Home shows the last sync and three recent events; saved history remains available offline. The unified firmware receives sensor broadcasts and stores one independent bracelet alarm. Battery operation and overnight timing need hardware checks. See [bracelet alarm setup](../../../docs/Bracelet-Wake-Alarm.md). See [event sync](../../../docs/Event-Sync.md).
- English interface, native Dynamic Type, VoiceOver labels, system Reduce Motion and restrained SF Symbols. Next: physical-device and assistive-technology testing.

## Structure

| Location | Responsibility |
|---|---|
| `Sources/SmartifyCore` | Packet validation and command transaction state |
| `App/CoreBluetoothTransport.swift` | Main-queue Core Bluetooth lifecycle |
| `App/TemperatureView.swift`, `TemperatureStore.swift`, `TemperatureTransport.swift` | Threshold editor, verified saves, live readings and Bluetooth communication with the sensor |
| `App/BraceletStore.swift` | Observable session and one-command gate |
| `App/AlarmStore.swift` | iOS 26 system alarm scheduling, saved records and foreground vibration requests |
| `App/NotificationStore.swift` | Local notification permission, fresh-event delivery and History navigation |
| `App/*View.swift` | Native Home, History, Alarms, Bracelet, Settings, Notifications and offline explorer container |
| `App/FindSignalView.swift` | Local signal simulation and playback controls |
| `App/WelcomeView.swift` | Entry animation, developer credits and Settings replay |
| `Resources/Explorer` | Bundled v13 concept, local scripts/photo/Lucide icons and license; no network or native command bridge |
| `Tests/SmartifyCoreTests` | Byte vectors and transaction behavior |
| `SmartifyUITests` | Explicit simulation through the native UI |
| `Docs` | Interface, GitHub audit, decisions and validation |

The native app uses Apple frameworks and the local `SmartifyCore` package. `SmartifyCore` is a local Swift package. Explorer icons reuse the existing bundled Lucide library under its included license.

## Verification commands

Run from this directory. Keep build products outside a cloud-synced Desktop folder: file-provider Finder metadata caused an ad-hoc signing failure during the first package run.

```sh
swift test --scratch-path /tmp/smartify-core-build
xcodebuild -project Smartify.xcodeproj -scheme Smartify -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/smartify-xcode-build \
  CODE_SIGNING_ALLOWED=NO build-for-testing
xcodebuild -project Smartify.xcodeproj -scheme Smartify -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/smartify-device-build \
  CODE_SIGNING_ALLOWED=NO build
```

For UI tests, select an available iPhone simulator in Xcode and use **Product → Test**. AlarmKit and notification tests need the corresponding iOS permissions. If iOS 27.2 Simulator denies alarms before displaying a prompt, open **Settings → Apps → Smartify → Alarms**, enable it and rerun the alarm cases. Tests cover the native simulated-bracelet flow, Explorer, signal playback, large text and welcome replay. They use Demo mode for Bluetooth. Use `xcrun simctl list devices available` to obtain a destination ID for command-line tests.

The checked-in project and resources are ready to build. To regenerate them, use `python3 Scripts/generate_project.py` for the project, `Scripts/bundle_explorer.py` to bundle the course workspace demo, and `node Scripts/render_assets.cjs` for the bracelet hero. The hero renderer uses the bundled Explorer model and preserves the [finished app icon](Artwork/README.md). Set `SMARTIFY_NODE_MODULES` to a directory containing `lucide` and `@napi-rs/canvas` if the default runtime is unavailable. These dependencies are needed only for resource generation.

See [all-branch GitHub audit](Docs/GitHub-Branch-Audit.md), [hardware handoff](Docs/Bracelet-BLE-Interface.md), and [validation](Docs/Validation.md). Current integration status: [validation](../../../docs/Validation.md).

## Alarms and notifications

Use **Alarms** to schedule, edit, disable or delete a system iPhone alarm on iOS 26 or later. The app still supports iOS 17; earlier versions show the alarm version requirement. Bracelet vibration requires Smartify to remain in the foreground with the bracelet connected and ready. The separate Bracelet alarm runs from a saved schedule on the bracelet. See [setup and clock reset behavior](../../../docs/Bracelet-Wake-Alarm.md).

**Home → Settings → Notifications** controls event notifications and includes a notification test. New events notify only after a completed sync is saved and only when they are no more than 30 seconds old. Open **Home → Settings → Bracelet alerts** for phone alerts, incoming calls, discovered apps, doorbell, sound, fire and Smartify alarm vibration switches. Offline choices stay with their bracelet and apply after reconnect. **Saved** means the bracelet confirmed persistence. Demo mode includes Messages, WhatsApp and Mail. Calls and app notifications are handled directly by the bracelet. See [Phone alerts](../../../docs/Phone-Alerts.md) for pairing and hardware tests. See the [alarm and notification guide](../../../docs/Alarms-Notifications.md).

## Voice control

Open **Settings → Voice control** for setup and example commands. Enable iPhone Voice Control or Android Voice Access in system accessibility settings. Controls have spoken names, including icon-only buttons.

Welcome uses a slowly rotating galaxy background, developer credits and a plain **Continue** action. Reduced motion keeps the galaxy still.
