# Browser demo validation

**Result: 43 Node tests and 6 Python tests passed.**

## Automated checks

| Area | Coverage |
|---|---|
| Distribution | Local asset references resolve. The standalone HTML contains its scripts, icons and photo. The embedded photo matches the source JPEG. |
| App logic | Alarm drafts and save recovery, wallpaper scenes, welcome timing, motion cancellation, wiring selection and photo targets |
| Offline cache | Index/photo retrieval under a subpath, request filtering, cleanup within the app's cache scope, and failed installation when an asset is missing |
| Local server | GET/HEAD, content types, cache headers, missing files, unsupported POST, directory listings, hidden paths, traversal and symlink escapes |
| Packaging | Repeatable output from a fresh Git archive; JavaScript syntax; inline-script CSP hashes; launcher help from another directory |
| Windows encoding | Simulated CP1252 file defaults produce valid UTF-8 output and matching CSP hashes |

Worker tests run in Node. Server tests use temporary files. Browser rendering and device interaction are covered by the manual checks below.

Code review found a Windows text-encoding issue in the packager. Explicit UTF-8 reads and LF output fixed it; the regression test passes. The native app and firmware results are recorded in [integration validation](Validation.md).

## Browser review

Desktop and 390 × 844 phone layouts were inspected. Simulated scan, selection, connection, vibration feedback and history refresh worked. The phone tab bar stays at the viewport bottom. The Inside view opens the model and prototype photo with component selection.

The browser caches a complete version. Close all Smartify tabs and reopen after downloading an update.

## Manual checks to run

| Platform | Check |
|---|---|
| iPhone Safari | Safe areas, rotation, 3D drag/pinch, component/photo transitions, keyboard, VoiceOver and Larger text |
| Android Chrome | Touch controls, TalkBack, keyboard resizing and performance |
| Desktop Safari/Chrome/Edge | Direct-file launch, saved state, keyboard navigation, layout and animation |
| Windows | Start-Demo.cmd with Python 3 |
| HTTPS installation | Install menu, offline reopening, storage errors and updates |
| Team computers | Repository access, ZIP download, firewall and local Wi-Fi access |

The browser editions simulate device connections, alarms and vibration patterns. Real BLE control is implemented in the native iPhone and Android apps. The native Android app is documented in [Android validation](Android-Validation.md).
