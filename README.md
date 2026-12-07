# Smartify

Smartify turns household events and phone alarms into distinct vibrations on a wearable bracelet. The doorbell and sensor module detect events. The bracelet provides the wrist alert. The native apps manage alarms, alert preferences, and event history.

## Final demo versions

| Component | Source on `main` | How to reproduce it |
| --- | --- | --- |
| [One-button doorbell](firmware/doorbell/doorbell.ino) | One active-low ring input on D2, buzzer driver on D5, green LED on D6. Each debounced press gets one event ID that repeats over Bluetooth for five seconds. | Build with `sh firmware/doorbell/build.sh`. Press once and check for one wrist alert. The host test follows the transmitted bytes into the bracelet receiver. |
| [Bracelet](firmware/bracelet/README.md#patterns-and-interface) | Pattern version 3 plays two pairs of short buzzes for a doorbell. Each buzz lasts 250 ms. The second pair starts 2.5 s after the first. | Build the radio profile for your board. Connect through **Bracelet → Device details** and check pattern version 3. Keep the bracelet powered for the [disconnected wake-up alarm](docs/Bracelet-Wake-Alarm.md). |
| [Sensor module](firmware/sensor_module/README.md) | The Nano reads the microphone and infrared sensor. It accepts heat settings over Bluetooth and saves them in flash. | Sensor FF0E0E13 uses the SPI/NINA 3 build. The [sensor guide](firmware/sensor_module/README.md#build-and-upload) includes the build, upload and pairing steps. |
| [iPhone app](apps/ios/Smartify/README.md) | **Home → Settings → Sensor temperature** reads the board’s supported range. **Saved** requires both a successful write and a matching readback. The app also handles alarms that ring during event sync. | Open the [Xcode project](apps/ios/Smartify/Smartify.xcodeproj), run on an iPhone, select the sensor by ID, change its threshold and reconnect to check it. Older sensor firmware caps the setting at 302 °F. The restored firmware supports 716 °F. |
| [Android app](apps/android/README.md) | The [November 17 debug APK](apps/android/downloads/Smartify-Android.apk) includes the Sprint 8 reconnection and navigation work. | Verify the [SHA-256](apps/android/downloads/SHA256SUMS) and install with the Android guide. The final app slides show iPhone. |

**What the team recorded.** At 0:44 the demo recording shows **Saved · 300.0 °F**. Slide 12 lists a **700.0 °F threshold** and identifies **720 °F** as the soldering-station display. The earlier [November 10 bench record](docs/validation/2026-11-10-sensor.json) confirms that iPhone 16 saved 65 °C to sensor FF0E0E13, read it back after restart and restored 60 °C. A second room-temperature run crossed a 20 °C threshold. [Demo recording](https://drive.google.com/file/d/1F8avijKgMyGjRWc4SFXUs_dhC6SW4WS4/view) · [Final slides](https://docs.google.com/presentation/d/14tpVctL68S1yMx7yUPSUwgV6rIMzEI1dpe3ZXK-gg2o/edit#slide=id.smartify_app_gallery_nov23) · [Sprint 8 log](https://docs.google.com/document/d/1glsB0KZ-9IdiOW_4WKNb6Rg2O6U7Ab10rrIeNRfO3H4/edit)

[December 7 build and test results](docs/validation/2026-12-07-final-demo.md)

**What still needs hardware.** The archived local doorbell sketch retained a mute input. This checkout adapts it to the demonstrated one-button wiring. The exact November 24 binaries on the doorbell, replacement bracelet, sensor and phones are unknown. A physical replay would verify delivery over the air, the felt rhythm, and the 700 °F save on the actual sensor. The evidence does not establish a 720 °F sensor reading.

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
| Test firmware on a computer | Run `sh firmware/doorbell/test.sh`, `sh firmware/bracelet/test.sh`, `sh firmware/sensor_module/test.sh`, and `sh firmware/libraries/SmartifySensors/test.sh`. |
| Check phone/bracelet compatibility | Run `python3 apps/ios/check_protocol.py`, `python3 apps/ios/check_event_protocol.py`, `sh apps/ios/test_phone_alarm_sync.sh`, `python3 apps/ios/check_temperature_protocol.py`, and `sh apps/ios/test_temperature_store.sh`. For physical checks, use the [event sync](docs/Event-Sync.md) and [wake-up alarm](docs/Bracelet-Wake-Alarm.md) guides. |
