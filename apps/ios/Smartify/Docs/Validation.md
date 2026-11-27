# Initial iPhone validation — October 18, 2026

This record covers the native foundation before firmware integration. See [current integration results](../../../../docs/Validation.md) for the matching phone-link firmware and eighth Swift test.

Environment: Xcode 27.1 (27A9275), Swift 6.4, iPhoneOS/iPhoneSimulator SDK 27.1 and an iOS 27.0 iPhone 17 simulator. Deployment target: iOS 17.

## Results

| Check | Result |
|---|---|
| Swift package | 7 tests passed |
| Debug app and UI-test targets | Built and installed on the Smartify QA simulator |
| Release device SDK, signing disabled | Build passed |
| Native complete-flow UI suite | 5 tests passed |
| Focused large-text switch test | Passed |
| Xcode project and Info.plist | plutil validation passed |
| Explorer resources | 9 JavaScript files parsed; 10 local HTML references resolved; photo embedded |
| Release build | Debug simulation symbols excluded |

Core tests cover packet fields, preview capability, one pending request, result correlation, BUSY, timeout and disconnect. Native UI tests use Debug simulation to cover scan/selection, information reading, manual preview, reconnection, errors, background cancellation and accessibility text sizes.

Native screenshots were inspected at standard and maximum text sizes. The simulation banner has its own layout space, and long screens scroll. Logs and screenshots from this initial run remain in the local `QA` folder.

## Follow-up checks

Run the app on a physical iPhone, including an iOS 17 device. Verify Bluetooth permissions, radio callbacks, characteristic failures, VoiceOver and the explorer in WKWebView. Follow the [joint bench matrix](Bracelet-BLE-Interface.md#joint-bench-acceptance) for motor and firmware behavior.

## Build notes

Desktop file-provider metadata caused an initial ad-hoc signing failure. Using a `/tmp` build directory resolved it. Xcode also emitted AppIntents metadata-skip and simulator version-lookup messages; builds and tests completed. Main-queue delegate declarations resolved the initial actor-conformance warnings.
