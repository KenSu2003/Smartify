# Smartify for iPhone

An English SwiftUI foundation for the team's screenless bracelet. It preserves the approved smoked-black, platinum-silver and moon-white appearance, an atmospheric Home and the v13 interactive explorer. Native screens own the real Bluetooth connection, validated device information and one finite vibration request.

## Open and run

1. Open `Smartify.xcodeproj` in Xcode. Select the **Smartify** scheme and an iPhone destination. Deployment target: iOS 17 or later; this project was built with Xcode 27.1.
2. For a physical iPhone, select your development team in **Signing & Capabilities** and enable Developer Mode on the phone. A signed hardware installation was not performed in this task.
3. Run. Real-device mode is the default. Open **Devices → Scan for bracelet**, select the bracelet, then check the read information and tap **Test vibration**.
4. Use the matching [bracelet bench firmware](../../firmware/SmartifyBracelet) and [bench guide](../../docs/Bench-Guide.md). Open its bounded phone window with serial `setup`; the original bracelet prototype branch does not expose this phone service.

To try the flow without hardware in a Debug build, open **Home → Settings → Simulated bracelet**. A persistent label identifies simulation. Return to **Devices**, scan, connect, read the example information and test. This path cannot activate hardware. The mock transport, simulation switch and enabling launch argument are absent from Release builds. There is no silent mock fallback.

The optional 3D explorer remains a concept: rotating, component focus, wiring, Inside and prototype-photo comparison are bundled offline. It cannot send Bluetooth commands. The Home hero is rendered from the same screenless model. The original web demo files are unchanged.

## Implemented and intentionally pending

- Implemented: service-filtered discovery; explicit selection; connection/discovery timeout; characteristic validation; notification subscription; DeviceInfo read/refresh; one serialized PREVIEW write; correlated Result; timeout/disconnect/radio/background cleanup; explicit development simulation.
- Matching bench firmware supplied: phone service, bounded setup, finite trigger scheduler, duplicate suppression and cancellation. Pending: physical motor measurement, real-radio validation, physical setup gesture and household sensor recovery. No physical vibration was verified.
- Alarm configuration and live household sensor status are not implemented in this increment. The Alarm tab explains this limitation without claiming to know an existing bracelet alarm; Home does not fabricate battery, sensor counts or alert readiness.
- English interface, native Dynamic Type, VoiceOver labels, system Reduce Motion and restrained SF Symbols. Full hardware and assistive-technology acceptance remains a team check.

## Structure

| Location | Responsibility |
|---|---|
| `Sources/SmartifyCore` | Packet validation and command transaction state |
| `App/CoreBluetoothTransport.swift` | Main-queue Core Bluetooth lifecycle |
| `App/BraceletStore.swift` | Observable session and one-command gate |
| `App/*View.swift` | Native Home, Devices, Settings and offline explorer container |
| `Resources/Explorer` | Bundled v13 concept, local scripts/photo/Lucide icons and license; no network or native command bridge |
| `Tests/SmartifyCoreTests` | Byte vectors and transaction behavior |
| `SmartifyUITests` | Explicit simulation through the native UI |
| `Docs` | Interface, GitHub audit, decisions and validation |

No third-party native runtime packages or package downloads are required. `SmartifyCore` is a local Swift package. Explorer icons reuse the existing bundled Lucide library under its included license.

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

For UI tests, select an available iPhone simulator in Xcode and use **Product → Test**. Tests never open the explorer or use real Bluetooth. Use `xcrun simctl list devices available` to obtain a destination ID for command-line tests.

The checked-in project/resources are ready to open. Optional regeneration: `python3 Scripts/generate_project.py`; resource regeneration uses `Scripts/bundle_explorer.py` and `Scripts/render_assets.cjs` from this course workspace. Set `SMARTIFY_NODE_MODULES` to a directory containing `lucide` and `@napi-rs/canvas` if the default bundled runtime is unavailable. Those tools are only needed to regenerate assets, not to build/run the app.

See [all-branch GitHub audit](Docs/GitHub-Branch-Audit.md), [Raul handoff](Docs/Raul-BLE-Interface.md), and [validation](Docs/Validation.md). Current integration status: [validation](../../docs/Validation.md).
