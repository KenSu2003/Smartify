# Smartify for Android

Smartify is a native Android app for bracelet connection, saved event history, alert preferences and phone alarms. It starts with real Bluetooth connection. Simulation is available through the development entry. The interface is English and uses the same smoked-black, platinum and moon-white palette as the iPhone app.

## Install the APK

Download [Smartify-Android.apk](downloads/Smartify-Android.apk) from this repository's `feat/shared-platform-demo` branch and open it on an Android phone. Allow installation from the browser or file manager when Android asks. The minimum version is **Android 8.0 / API 26**. This is a development APK for team testing.

With Android platform tools and USB debugging enabled, install from the repository root:

```sh
adb install -r android/downloads/Smartify-Android.apk
```

If Android reports a signing-key mismatch with a previous development build, uninstall that build before installing. Uninstalling clears its local history, settings and alarms.

## Development simulation

Launch the Debug app with the development entry:

```sh
adb shell am force-stop edu.duke.smartify
adb shell am start -n edu.duke.smartify/.MainActivity --ez developer_tools true --ez simulate_bracelet true
```

Simulation ends when the app process closes. A normal cold launch uses real Bluetooth. Older saved Demo preferences are ignored.

1. Welcome shows the developer credits for about 2.5 seconds, then returns to the app. It appears again when returning from the background.
2. Open **Bracelet → Scan for bracelet**, then select **Smartify Demo Bracelet**. The simulated device ID is `12345678` in hexadecimal.
3. Open **History** to see three sample events. **Sync now** merges the same events without duplicates. Disconnect or reopen the app to view the saved history offline.
4. Try **Test vibration**. Demo mode reports a simulated result; it does not vibrate a physical bracelet.
5. Open **Bracelet alerts**. Change Doorbell, Sound detected, Fire alarm and Smartify alarms independently. Calls have a separate switch; app switches filter ordinary notifications. Changes made while disconnected wait for the next connection. Demo and real-device preferences and histories are stored separately.
6. Enable **Phone alerts** and try **Preview a call** or **Preview a message**. These explicit Demo actions display simulated results. Actual phone notifications are not forwarded in Demo mode.
7. Open **Bracelet → Find signal** for the signal simulation.

The 3D model is hidden from everyday navigation. To show it in a Debug build:

```sh
adb shell am force-stop edu.duke.smartify
adb shell am start -n edu.duke.smartify/.MainActivity --ez developer_tools true --es route Settings
```

Development Settings contains **Demo mode** and **Bracelet model**. **Bracelet → Find signal** is also development-only.

Alarms are scheduled on the phone even while the bracelet is in Demo mode. Use a short test alarm deliberately; do not treat the Demo switch as an alarm mute.

## Connect real hardware

Launch Smartify normally, put the bracelet into phone setup mode, then open **Bracelet → Scan for bracelet** and select it. Android requests Bluetooth permissions when you choose to scan. Android 8–11 also require the location permission used by BLE scanning. A foreground connection notification provides a Disconnect action while the native connection is active.

| Bracelet firmware | Available behavior |
|---|---|
| Original raw prototype | Vibration write/read only. A successful write is not a firmware-confirmed motor result. |
| Shared Smartify firmware | Device information and vibration commands; optional event history and bracelet-setting interfaces when advertised by the firmware |
| Shared firmware with Android relay | Optional encrypted phone-notification relay after pairing and explicit opt-in |

Saved history remains available without a connection. Reconnect deliberately after a disconnect; live relay state is established again for the new session. The local 3D view does not represent a live hardware measurement.

## Phone alerts and privacy

Enable **Bracelet alerts → Phone alerts** and grant Smartify notification access in Android settings. This is separate from permission for Smartify to display its own notifications. App switches appear as actual notifications are observed; Android may display a package name when an app label is unavailable.

The relay sends only a category and session UID. Notification titles and bodies are not stored or transmitted. Calls are recognized through Android `CATEGORY_CALL` notifications, including supported VoIP apps that use that category. Other ongoing service notifications and group summaries are ignored. Calls remain independent of the app switch for ordinary notifications.

Turning a source off stops forwarding that source. Changing local preferences does not claim success on the bracelet until its result is received. Notification access, pairing, Android background behavior and each calling app's notification behavior still need physical-device verification.

## Alarms

In **Alarms**, add a time and label and choose once or daily. Allow exact alarms when Android requests that special access, and allow Smartify notifications with its alarm channel enabled. The schedule uses the phone's local time zone.

An alarm posts a phone alert. If a compatible bracelet is connected and **Smartify alarms** is enabled, the app also requests a bracelet vibration. A busy connection can hold that request for up to 30 seconds; disconnecting or disabling the source discards it. The app does not reconnect automatically to deliver an expired alarm. Actual phone sound and motor delivery remain bench checks.

## Build from source

Use **JDK 17**, **Android SDK 36**, Android Gradle Plugin **8.13.0**, and the checked-in **Gradle 8.13** wrapper. The app targets API 36 and supports API 26+. It uses native Android views rather than Compose. The first build downloads dependencies.

Open the repository's `android` folder in Android Studio, select JDK 17 for Gradle, install SDK Platform 36 through SDK Manager, and run the `app` configuration. For a terminal build, set the SDK location with Android Studio's `local.properties` or `ANDROID_HOME`.

From the `android` folder on macOS or Linux:

```sh
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
```

On Windows PowerShell:

```powershell
.\gradlew.bat :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
```

The local build is `app/build/outputs/apk/debug/app-debug.apk`. The build copies the repository's shared Explorer assets into the APK; keep the full repository checkout when building. To run instrumented checks with a connected emulator or phone:

```sh
./gradlew :app:connectedDebugAndroidTest
```

Use `gradlew.bat` for that command on Windows. See [Android validation](../docs/Android-Validation.md) for the verification scope and pending physical checks. The separate [browser edition](../web/README.md) runs in Safari or Chrome and remains fully simulated.

## Voice control

Open **Settings → Voice control** for setup and example commands. Enable iPhone Voice Control or Android Voice Access in system accessibility settings. Controls have spoken names, including icon-only buttons.

Welcome uses a slowly rotating galaxy background, developer credits and a plain **Continue** action. Reduced motion keeps the galaxy still.
