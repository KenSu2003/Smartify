# Android validation

The native app targets SDK 36, supports API 26+, and builds with Java 17 and Gradle 8.13. Build/test commands and installation instructions are in [the Android README](../apps/android/README.md).

## Software verification scope

| Area | Checks |
|---|---|
| Protocol | Packet length/version validation, request correlation, source masks, call settings and optional encrypted relay packets |
| Event history | Complete snapshot merge, event identity, deduplication, bounded retention and persistence failure handling |
| Notification policy | Opt-in master switch, separate calls/app rules, own-app/group-summary/old-event suppression, updates, removals and reused notification keys |
| Alarms | Local-time calculation, once/daily behavior and daylight-saving boundaries |
| Demo integration | Explicit scan/select/connect, sample history, simulated results, queued settings, disconnect and offline state |
| Lifecycle | Welcome and route restoration, alarm draft recreation, API 26 compatibility paths and inaccessible controls during Welcome |
| Packaging | APK build, lint, local Explorer assets and downloadable artifact checksum |

Verified on October 21, 2026:

- 21 JVM tests passed.
- 8 instrumented tests passed on the Android 16 / API 36 ARM64 emulator.
- Debug APK build passed. Lint reported 0 errors and 13 warnings; warnings cover pinned dependency versions, compatibility attributes, English text and synchronous durability checks.
- Home was visually inspected from the instrumented screenshot. It shows status, recent events and visible bottom navigation.
- [build.json](../apps/android/downloads/build.json) records the commit that first contained this APK and its SHA-256. [SHA256SUMS](../apps/android/downloads/SHA256SUMS) verifies the download.

Physical checks below remain pending.

## Reproducible commands

From `android` on macOS or Linux:

```sh
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
./gradlew :app:connectedDebugAndroidTest
```

On Windows, replace `./gradlew` with `.\gradlew.bat`. The second command requires a connected emulator or physical device. Keep unit, lint and instrumented results separate. The team artifact is [Smartify-Android.apk](../apps/android/downloads/Smartify-Android.apk).

## Manual Demo acceptance

- Launch, check the the developer credits credits, and return from the background on History and while editing an alarm. Confirm the route and draft remain intact; rotate during an alarm edit.
- Scan, select and connect the simulated bracelet (`12345678`). Confirm three initial history events, repeated refresh without duplicates, offline history and separation from real-device history.
- Try vibration, phone call/message simulations, independent source switches, offline edits and reconnect. Confirm the UI distinguishes a pending setting from a confirmed save.
- Inspect phone and tablet layouts, large text, TalkBack, keyboard focus, system bars, and dark-mode contrast. Test API 26 and a current Android version.
- Launch with `developer_tools=true` and open the local 3D explorer. Verify drag/zoom, component focus, photo selection, wiring and back navigation. Confirm Find signal is labeled as a simulation.

## Physical acceptance — pending

| Area | Required evidence |
|---|---|
| Permissions | Scan without permission; grant/deny/revoke Bluetooth and notification access; exact-alarm and notification permission flows |
| Pairing | Pair an Android phone with compatible shared firmware; verify encrypted relay/settings access and rejection before authorization |
| BLE lifecycle | Discovery, device selection, disconnect, reconnect, out-of-range recovery, screen lock, app backgrounding and the foreground-service Disconnect action |
| History | Produce actual household events; refresh repeatedly; restart the phone app and bracelet; verify stable identities, timestamps and saved offline history |
| Preferences | Change each household source, Calls and individual apps; edit while disconnected or busy; reconnect and verify confirmed bracelet settings |
| Notification relay | New ordinary notifications, supported cellular/VoIP `CATEGORY_CALL` notifications, updates, removals, reused keys, disabled apps, group summaries and ongoing non-call notices |
| Privacy | Inspect stored data and relay packets to confirm notification title/body text is absent; Demo mode must not forward system notifications |
| Motor | Observe the physical vibration for a confirmed command and each supported source. A protocol success alone is insufficient. |
| Alarms | Test once/daily phone alerts, local time-zone changes, reboot restoration and notification-channel settings. With the bracelet connected, verify immediate delivery and a busy request queued for at most 30 seconds; verify cancellation on disconnect or source disable. |
| Older prototype | Confirm vibration-only compatibility without claiming history, settings or Android relay support |

Use a designated test bracelet for firmware-dependent checks. Record phone model/Android version, bracelet firmware revision, permissions, steps and observed results.
