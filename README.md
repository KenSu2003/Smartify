# Smartify

Smartify is a wearable alert system. A bracelet turns household events, phone notifications, and alarms into vibration patterns. This repository contains the device firmware, the iPhone and Android apps, and the team's bench prototypes.

## Run an app

| Platform | Start here |
| --- | --- |
| iPhone | Open the [Xcode project](apps/ios/Smartify/Smartify.xcodeproj), select **Smartify** and an iPhone, then run the app. [Signing and Bluetooth setup](apps/ios/Smartify/README.md) |
| Android | Open [apps/android](apps/android) in Android Studio to build this revision. An [earlier debug APK](apps/android/downloads/Smartify-Android.apk) is available for Android 8 or later. [Build and pairing](apps/android/README.md) |
| Browser demo | Open [Smartify-Demo.html](demos/web/Smartify-Demo.html) from a downloaded copy of the repository to try the interface with simulated devices. [Run it on a phone](demos/web/README.md) |

## Choose a board

| Device | Firmware and hardware |
| --- | --- |
| Bracelet · Nano 33 IoT | [Sketch and upload guide](firmware/bracelet/README.md). Drives the vibration motor, receives household alerts, and connects to a phone over Bluetooth. Choose the radio profile for your board. |
| Doorbell · Nano 33 IoT | [Doorbell sketch](firmware/doorbell/doorbell.ino). A button press broadcasts a numbered event so the bracelet can recognize repeated transmissions from the same press. [Packet format](docs/Household-Alerts.md) |
| Sensor module · Nano 33 IoT | [Firmware and wiring](firmware/sensor_module/README.md). Reads a microphone and infrared thermometer, then advertises the vibration code for the highest-priority active event. [KiCad design](firmware/sensor_module/schematics/sensor_module) |
| Heat alarm · ESP32 | [Firmware and wiring](firmware/fire_alarm/README.md). Sounds a buzzer when the infrared sensor reads an object temperature of 60 °C or higher. The sensor module can detect the tone. |

The doorbell and bracelet share the [household packet library](firmware/libraries/SmartifySensors). The sensor module uses a separate Bluetooth format. Its three-digit suffix identifies a vibration pattern. On household nodes, that suffix identifies an event type. See the [radio formats](docs/Radio-Formats.md) before pairing or modifying a node.

## Build and test

Run these commands from the repository root. The bracelet and doorbell build scripts require Arduino CLI. Host tests use a C++ compiler, Python 3, and Swift.

```sh
sh firmware/bracelet/build.sh
sh firmware/doorbell/build.sh
sh firmware/bracelet/test.sh
sh firmware/libraries/SmartifySensors/test.sh
python3 apps/ios/check_protocol.py
python3 apps/ios/check_event_protocol.py
sh apps/ios/test_phone_alarm_sync.sh
```

For Android, run `./gradlew testDebugUnitTest lintDebug assembleDebug` from `apps/android`. For physical checks, use the [bench guide](docs/Bench-Guide.md), [event sync guide](docs/Event-Sync.md), and [bracelet wake-up alarm guide](docs/Bracelet-Wake-Alarm.md).

## Prototypes and project history

The [prototype index](prototypes/README.md) identifies the early button and motor tests, both acoustic radio designs, and the phone sound-classifier experiment. The [branch map](docs/Branch-Map.md) shows where each branch's work lives on `main`.
