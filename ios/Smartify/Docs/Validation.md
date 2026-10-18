> Historical iPhone-foundation record from before firmware integration. For the current branch status and reproducible checks, see [integration validation](../../../docs/Validation.md) and [Raul handoff](../../../docs/Raul-Handoff.md). Local `QA/` logs/screenshots referenced below are not part of the repository.

# Validation — October 18, 2026

Environment: Xcode 27.1 (27A9275), Swift 6.4 compiler, iPhoneOS/iPhoneSimulator 27.1 SDK, iOS 27.0 simulator. Deployment floor is iOS 17; execution on an iOS 17 device was not performed. A separate **Smartify QA** iPhone 17 simulator was created; unrelated simulators were not used.

## Results

| Check | Result | Evidence |
|---|---|---|
| Pure Swift package | 7 tests passed | `QA/core-tests-final.log` |
| Debug simulator target and UI-test target | Build succeeded; final app installed on Smartify QA | `QA/simulator-build-final.log`, subsequent UI builds |
| Release device SDK, signing disabled | Build succeeded | `QA/device-build-final.log` |
| Native complete-flow UI regression | 5 tests passed, 0 failures | `QA/ui-tests-final.log` |
| Large-text switch isolation, focused regression | 1 test passed | `QA/switch-test.log` |
| Project and Info.plist syntax | `plutil` passed | Generated project opens/builds successfully |
| Offline explorer packaging | 9 JavaScript files passed `node --check`; 10 local HTML references resolve; photo embedded; original source hashes match | `Resources/Explorer/source-manifest.json` |
| Release mock isolation | No `MockBraceletTransport` or `setSimulation` symbols in the Release binary | `xcrun nm` inspection |
| Final read-only code review | No Critical/Important static finding; alarm wording corrected | `Docs/Review.md` |

Core coverage: little-endian vectors; exact length/version/role/mode/reserved validation; preview capability; single pending request; mismatched, duplicate and late results; busy response; deadline and disconnect uncertainty; GATT acknowledgment not sufficient for acceptance.

Native UI coverage uses explicitly enabled debug simulation: discovery/selection, read information, two manual requests, disconnect/reconnect, timeout, BUSY, radio-unavailable presentation, pending-request background cancellation, largest accessibility text and switching back to a clean real mode. These tests do not exercise the radio stack.

## Visual inspection

Native simulator screenshots were inspected at normal and largest accessibility text sizes. The simulation banner initially overlapped the Settings toolbar; it now owns layout space above the tab content. Large-text Home status no longer squeezes the connected/not-connected word beside an oversized symbol. Screens scroll instead of shrinking text. Native Settings and the real-mode Devices page remain reachable at maximum text size.

Screenshots: `QA/home.png`, `QA/devices.png`, `QA/vibration-accepted.png`, `QA/home-large-text.png`, `QA/settings-large-text.png`, `QA/devices-large-text.png`. They show a simulated session unless the banner has been disabled. Readability checks do not replace a VoiceOver or user study.

## Limits and next bench checks

- No compatible bracelet firmware was available on the verified GitHub branch tips. No physical connection, motor actuation, battery state or sensor coexistence was tested.
- No signed iPhone installation or App Store distribution was performed. Simulator and device-SDK builds establish compilation, not hardware operation.
- The existing restriction on local web-demo navigation was honored. The bundled explorer was checked as source/resources only; it was not opened or automated in a browser or WKWebView. Manual on-device explorer rendering remains an integration check.
- Real Bluetooth permissions, radio transitions, callback ordering, malformed characteristics and notify failures need the hardware matrix in `Raul-BLE-Interface.md`. The pure packet tests and simulated UI do not substitute for these.
- First package build failed ad-hoc signing because Desktop file-provider metadata added FinderInfo. Building with a `/tmp` scratch path resolved it without changing signing/security settings. CLI build products remain outside the synced workspace.
- Xcode emits “no AppIntents.framework dependency” metadata-skip warnings, plus simulator diagnostic version-lookup messages. They did not prevent builds or test execution. Actor-conformance compiler warnings in the initial build were resolved by explicit main-queue delegate conformances.

No GitHub write, external message or firmware flashing was performed. The course workspace is not a Git checkout; all new app work remains in `ios/Smartify`.
