# iPhone, Android, and browser

All three live on `feat/shared-platform-demo` at `3d87afb`, under `source/shared-platform/`. The interface language is English. The colors are smoked black, platinum silver, and moon white.

The native apps talk to a bracelet. The browser never does.

## iPhone

Project: `source/shared-platform/ios/Smartify/Smartify.xcodeproj`.

The project README states deployment target iOS 17 or later, built with Xcode 27.1. Open the Smartify scheme. For a physical phone, select a development team under Signing & Capabilities and turn on Developer Mode. Welcome closes after 2.5 seconds, or sooner if the user continues.

Real Bluetooth is the default.

1. Build and upload the unified bracelet firmware.
2. In the app, open **Bracelet → Scan for bracelet → Smartify Bracelet**.
3. Compare **Device details** with the serial source id.
4. Let the first sync finish. A fresh board reports its scan state and zero events.
5. Tap **Test vibration**. On pattern version 2 this is medium for five seconds.

A standalone prototype that only has the one-byte vibration characteristic appears as **Prototype bracelet**. The app writes the byte `2`, shows **Command sent** when the write is acknowledged, and writes `0` on disconnect. Device information, history, and phone alerts require the unified sketch. An unknown layout shows **Firmware update needed**.

Debug extras, added as launch arguments on the Debug scheme:

| Argument | Result |
|---|---|
| `--developer-tools` | Settings gains Demo mode and the bracelet model |
| `--simulate-bracelet` | Starts in simulation |

Release builds use the real Bluetooth transport.

App structure worth knowing before editing:

| Location | Responsibility |
|---|---|
| `Sources/SmartifyCore` | Packet checks and the one-command transaction |
| `App/CoreBluetoothTransport.swift` | Core Bluetooth, on the main queue |
| `App/BraceletStore.swift` | Session state |
| `App/AlarmStore.swift` | System alarms on iOS 26+, and the request to vibrate when the app is in front |
| `App/NotificationStore.swift` | Local notifications for fresh household events |

System alarms need iOS 26. The app still installs on iOS 17 and shows the version requirement there. A system alarm vibrates the bracelet only while Smartify is in the foreground and the bracelet is connected. The separate bracelet alarm is stored on the board and runs while the phone is away.

Event notifications fire only for a newly synced event whose age is 0 through 30 seconds.

Checks, from `ios/Smartify/`, keeping build products out of a cloud-synced folder:

```sh
swift test --scratch-path /tmp/smartify-core-build
xcodebuild -project Smartify.xcodeproj -scheme Smartify -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/smartify-xcode-build \
  CODE_SIGNING_ALLOWED=NO build-for-testing
xcodebuild -project Smartify.xcodeproj -scheme Smartify -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/smartify-device-build \
  CODE_SIGNING_ALLOWED=NO build
```

## Android

Package id: `edu.duke.smartify`. Minimum Android 8.0, API 26. Target API 36. UI toolkit: Android views. JDK 17, Android Gradle Plugin 8.13.0, Gradle wrapper 8.13.

Install the checked-in debug APK:

```sh
adb install -r android/downloads/Smartify-Android.apk
```

A signing-key mismatch means uninstall the older development build first. Uninstalling clears history, settings, and alarms on that phone.

Build from `source/shared-platform/android/`:

```sh
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
```

The new APK is `app/build/outputs/apk/debug/app-debug.apk`. The build copies Explorer assets from the rest of the snapshot, so keep the full `source/shared-platform` tree when compiling.

A normal launch uses real Bluetooth. Android 8–11 also need the location permission that BLE scanning uses on those versions. Simulation is a separate debug start:

```sh
adb shell am force-stop edu.duke.smartify
adb shell am start -n edu.duke.smartify/.MainActivity --ez developer_tools true --ez simulate_bracelet true
```

The simulated device id is `12345678`. Simulation ends when the process is killed.

Phone alerts need notification access, which is separate from permission for Smartify to show its own notifications. The relay sends kind and session UID only. Kind 1 is a call, kind 2 is an ordinary notification. Titles and bodies stay on the phone. Calls are recognized from Android `CATEGORY_CALL`, including VoIP apps that use that category.

Alarms use the phone time zone. If **Smartify alarms** is on and a compatible bracelet is connected, the app also requests a vibration. A busy link can hold that request for up to 30 seconds. The app does not reconnect on its own to deliver an alarm that already expired.

## Browser

Open `source/shared-platform/web/Smartify-Demo.html` on a computer. It is self-contained. No package install and no server are required for that file.

To reach a phone on the same Wi-Fi, from the shared-platform root:

```sh
python3 scripts/run_demo.py --lan
```

Windows: `py -3 scripts/run_demo.py --lan`. Launchers: `Start-Demo.command` and `Start-Demo.cmd`. Python 3.9 or newer is required on the computer only. Use the printed phone URL. `localhost` on the phone points at the phone.

`web/public` is the editable source. `web/Smartify-Demo.html` and `web/public/sw.js` are generated. After an edit:

```sh
python3 scripts/package_demo.py
python3 -m unittest discover -s web/tests -p 'test_*.py'
node --test web/tests/*.test.cjs
```

Add `?developer=1` to open the 3D model and the demo tools. History in the browser keeps up to 100 records and no notification text. Alarm dates in the demo use Eastern Time.

## Shared product behavior

| Behavior | Where it is true |
|---|---|
| Welcome credits, then 2.5 seconds | iPhone, Android, browser |
| Scan and connect are explicit | All three. The browser's scan is simulated |
| History remains after disconnect | Native apps, from saved sync. Browser, from local storage |
| Alert switches can be edited while disconnected and apply on the next connection | Native apps. **Saved** means the bracelet confirmed |
| Voice control names, including icon-only buttons | All three, after the platform accessibility feature is enabled |
| Reduce Motion stops the welcome motion | All three |

The 3D bracelet model is a development view. It is not a live reading from the hardware.
