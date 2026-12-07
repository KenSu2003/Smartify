# Smartify

Smartify turns household events and phone alarms into distinct vibrations on a wearable bracelet. The doorbell and sensor module detect events. The bracelet provides the wrist alert. The native apps manage alarms, alert preferences, and event history.

## What matches the November 24 final demo?

`main` brings together the team's published branches. It reproduces parts of the demonstration. The iPhone-to-sensor heat settings and the bracelet’s paired doorbell rhythm are the main gaps. This comparison uses the source at [`f314d19`](https://github.com/KenSu2003/Smartify/tree/f314d19ac7e0263b9e409246e5814685b7e92db8) and the [final slides](https://docs.google.com/presentation/d/14tpVctL68S1yMx7yUPSUwgV6rIMzEI1dpe3ZXK-gg2o/edit), [recording](https://drive.google.com/file/d/1F8avijKgMyGjRWc4SFXUs_dhC6SW4WS4/view), and [Sprint 8 log](https://docs.google.com/document/d/1glsB0KZ-9IdiOW_4WKNb6Rg2O6U7Ab10rrIeNRfO3H4/edit).

| Component | What the demo used | What is on `main` |
| --- | --- | --- |
| Doorbell | One physical ring button on D2, a buzzer driver on D5, and a green LED on D6. | The [sketch](firmware/doorbell/doorbell.ino) supports that wiring and sends numbered press events. It also reads an optional D4 mute button and drives a D7 mute LED. D4 can stay unwired. A November 11 radio capture saw the legacy doorbell name without a numbered packet. The exact firmware used on demo day is unconfirmed. |
| Sensor module | The iPhone could save a new heat threshold to the sensor. At **0:44** in the recording, the screen shows **Saved** and **300.0 °F**. | The [sensor sketch](firmware/sensor_module/sensor_module.ino) detects sound and temperature. Its heat threshold is fixed in the source at **60 °C (140 °F)**. Its Bluetooth characteristic publishes the event code and has no threshold-write operation. |
| Bracelet | The final slides describe **two pairs of short buzzes** for a doorbell press. The team installed a replacement bracelet board during Sprint 8. | The [receiver](firmware/bracelet/HouseholdAlerts.h) accepts doorbell events, but version 2 repeats an evenly spaced pulse for five seconds. Local snapshot `df81a2a` has the paired rhythm in version 3. The November 5 flash record predates the November 17 replacement. The installed revision on the replacement board is unknown. |
| iPhone app | The final app showed alarms, history, alert preferences, and a sensor screen that could read and save the heat limit. | [The app](apps/ios/Smartify/App) includes alarms, history, alert settings, and the November 19 alarm-during-sync fix. The sensor screen and its Bluetooth read/write code are missing. [Final iPhone software notes](https://drive.google.com/file/d/1CuATlHDPxyfzvq9RJbIvEdQUbFYdZede/view) |
| Android app | Sprint 8 records an updated Android package. The final app slides show the iPhone. | The [downloadable APK](apps/android/downloads/Smartify-Android.apk) dates to **November 5**. Its checksum is verified. The November 17 local debug APK includes newer reconnection and navigation code. The exact Sprint 8 APK is unconfirmed. |

**Temperature evidence.** Slide 12 lists a **700.0 °F threshold** and labels **720 °F** as the soldering-station display. The 720 °F figure is not a verified sensor reading. The earlier local sensor and iPhone snapshot (`fd28ecb`) supports saved thresholds up to **150 °C (302 °F)**. It can explain the 300 °F workflow, but cannot reproduce the slide’s 700 °F setting. [Slide 12](https://docs.google.com/presentation/d/14tpVctL68S1yMx7yUPSUwgV6rIMzEI1dpe3ZXK-gg2o/edit#slide=id.smartify_app_gallery_nov23)

## Repository map

| Folder | Purpose |
| --- | --- |
| [firmware/](firmware) | Arduino sketches for the four physical devices and their shared radio code. |
| [apps/](apps) | Native iPhone and Android apps that connect to hardware. |
| [demos/](demos) | Browser simulation and its macOS and Windows launchers. |
| [prototypes/](prototypes/README.md) | Earlier bench sketches, radio experiments, and the phone sound classifier. |
| [docs/](docs) | Setup, Bluetooth protocols, test records, and design history. |
| [.github/workflows/](.github/workflows) | Automated Android build, lint, and browser tests. |

### Firmware and hardware

| Device | Where to work |
| --- | --- |
| Bracelet · Nano 33 IoT | [Firmware and radio profiles](firmware/bracelet/README.md) · [Host tests](firmware/bracelet/tests) |
| Doorbell · Nano 33 IoT | [Button debounce, buzzer, LED and radio](firmware/doorbell) · [Household packet format](docs/Household-Alerts.md) |
| Sensor module · Nano 33 IoT | [Sound and temperature firmware, event table and wiring](firmware/sensor_module/README.md) · [KiCad schematic, PCB and footprints](firmware/sensor_module/schematics/sensor_module) |
| Heat alarm · ESP32 | [Infrared sensor and test buzzer](firmware/fire_alarm/README.md) · [Serial diagnostic](firmware/fire_alarm/serial_test) |
| Shared library | [SmartifySensors source](firmware/libraries/SmartifySensors/src) · [Packet and event tests](firmware/libraries/SmartifySensors/tests) |

The sensor module and household transmitters assign different meanings to the same Bluetooth name suffix. Check the [radio formats](docs/Radio-Formats.md) when tracing an alert. Printable enclosures for the bracelet, doorbell and sensor module are in the shared Drive [3D printing folder](https://drive.google.com/drive/folders/1wOrya_g_RMF8pcFNPmjzjhxf_kl8Bj1e).

### Apps and browser demo

- **iPhone.** [App](apps/ios/Smartify/App) holds screens and Bluetooth transport. [SmartifyCore](apps/ios/Smartify/Sources/SmartifyCore) handles protocol and alert logic. Start with the [iPhone setup guide](apps/ios/Smartify/README.md) or [Bluetooth contract](apps/ios/Smartify/Docs/Bracelet-BLE-Interface.md). [Core tests](apps/ios/Smartify/Tests) and [UI tests](apps/ios/Smartify/SmartifyUITests) cover those layers. [Resources](apps/ios/Smartify/Resources), [artwork](apps/ios/Smartify/Artwork), and [scripts](apps/ios/Smartify/Scripts) hold bundled assets and their generation tools.
- **Android.** [Main source](apps/android/app/src/main) contains screens, Bluetooth services, alarms, and resources. [Unit tests](apps/android/app/src/test) run on a computer. [Device tests](apps/android/app/src/androidTest) run on an emulator or phone. [Downloads](apps/android/downloads) contains the archived APK, checksum and build record. [Build and pairing guide](apps/android/README.md)
- **Browser.** [Web source and assets](demos/web/public), [tests](demos/web/tests), and the [packager](demos/web/package_demo.py) produce the standalone demo. The [web guide](demos/web/README.md) explains local and phone access.

### Prototypes and project records

- **Bench hardware.** [Original two-button doorbell](prototypes/doorbell-bench) · [PlatformIO bracelet motor tests](prototypes/bracelet-platformio) · [Acoustic tone detector](prototypes/acoustic-node) · [Numbered acoustic transmitter](prototypes/SmartifyAcoustic).
- **Phone sound classifier.** The [YAMNet experiment](prototypes/phone-sound-classifier) includes a Python microphone runner, label map and Android service scaffold. It has [separate Python dependencies](prototypes/phone-sound-classifier/requirements.txt).
- **Project records.** The [bench guide](docs/Bench-Guide.md) gives hardware check procedures. [Bench data](docs/bench) holds the power-measurement sheet. [Validation](docs/validation) holds dated checks. [Plans](docs/plans) and [specifications](docs/specs) preserve earlier design decisions. The [branch map](docs/Branch-Map.md) traces the source of each component.
- **Root files.** [LICENSE](LICENSE) covers the project. [requirements.txt](requirements.txt) describes the standard-library Python tools. [CI configuration](.github/workflows/android-web.yml) lists the checks GitHub runs automatically.

## Run or test this checkout

| Goal | Start here |
| --- | --- |
| Run the iPhone app | Open [Smartify.xcodeproj](apps/ios/Smartify/Smartify.xcodeproj) in Xcode. Select the **Smartify** scheme and an iPhone. |
| Build Android | From [apps/android](apps/android), run `./gradlew testDebugUnitTest lintDebug assembleDebug`. |
| Try the browser interface | Open [Smartify-Demo.html](demos/web/Smartify-Demo.html) from a downloaded checkout. |
| Build the bracelet or doorbell | From the repository root, run `sh firmware/bracelet/build.sh` or `sh firmware/doorbell/build.sh`. Choose the [bracelet radio profile](firmware/bracelet/README.md) that matches your board. |
| Build the sensor module or heat alarm | Use the board and library instructions for the [Nano sensor module](firmware/sensor_module/README.md) or the [ESP32 heat alarm](firmware/fire_alarm/README.md). |
| Test firmware on a computer | Run `sh firmware/bracelet/test.sh` and `sh firmware/libraries/SmartifySensors/test.sh`. |
| Check phone/bracelet compatibility | Run `python3 apps/ios/check_protocol.py`, `python3 apps/ios/check_event_protocol.py`, and `sh apps/ios/test_phone_alarm_sync.sh`. For physical checks, use the [event sync](docs/Event-Sync.md) and [wake-up alarm](docs/Bracelet-Wake-Alarm.md) guides. |
