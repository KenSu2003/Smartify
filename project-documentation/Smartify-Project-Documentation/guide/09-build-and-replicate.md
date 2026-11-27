# Build and replicate

Work from the snapshots in this package, or check out the same commits from `https://github.com/KenSu2003/Smartify.git`. The commands below assume the snapshot paths.

Record the commit, board id, port, NINA version, and phone OS in the bench notes before you change firmware. The evidence block is in `source/shared-platform/docs/Bench-Guide.md`.

## Tools

| Tool | Where it is required | Version used by this project |
|---|---|---|
| Arduino CLI | All firmware | 1.3 or newer. First build downloads pinned cores and libraries |
| SAMD core | Every Nano 33 IoT | 1.8.14 |
| ESP32 board support | Heat alarm | Arduino-ESP32, board ESP32 Dev Module or the WROOM-32E board you have |
| ArduinoBLE | Sensor module, doorbell, UART bracelet | Sensor nodes pin 1.4.1. Sensor-module sketch asks for NINA firmware 1.4.8 or newer |
| Adafruit MLX90614 Library | Heat alarm and sensor module | Library Manager name **Adafruit MLX90614 Library** |
| Adafruit DRV2605 | Bracelet | 1.2.4, with BusIO 1.17.4 |
| FlashStorage | Bracelet | 1.0.0 |
| Arduino_SpiNINA | SPI bracelet profile only | 0.0.2, with ArduinoBLE 2.1.0 |
| C++ compiler with ASan and UBSan | `scripts/test_firmware.sh` | C++11 |
| Python | Protocol checks and browser demo | 3.9 or newer for the demo server. Protocol checks need Python 3 |
| Xcode | iPhone app | Project README: Xcode 27.1, iOS 17 deployment target |
| Android Studio or the Gradle wrapper | Android app | JDK 17, Android SDK 36, Android Gradle Plugin 8.13.0, Gradle 8.13 |
| Node.js | Browser tests and optional asset regeneration | Not required to open the demo |
| KiCad | Sensor-module board | Open `sensor_module.kicad_pro` |

## 1. Heat alarm

```text
source/fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino
```

If the serial port is silent, upload `serial_test.ino` with USB CDC On Boot disabled and confirm `hello from ESP32` at 115200. Then upload `fire_alarm.ino`. Warm a surface above 60 °C in front of the MLX90614 and confirm Serial shows `Alarm: ON` and the SFM-27 stays on without chopping.

## 2. Sensor module

From `source/sensor_module/`:

```bash
arduino-cli compile --fqbn arduino:samd:nano_33_iot src/sensor_module
arduino-cli upload -p YOUR_PORT --fqbn arduino:samd:nano_33_iot src/sensor_module
arduino-cli monitor -p YOUR_PORT -c baudrate=115200
```

Confirm `Mic fs=` is at least 8000. With the heat-alarm buzzer running nearby, confirm a fire row, pattern 3, and a name ending in `003`. Cover or remove the MLX90614 and confirm sound still runs. Heat a surface above 60 °C in the sensor's view and confirm the high-temperature row, pattern 2, unless fire is also true. Fire's priority is 30 and temperature's is 20, so fire wins when both match.

## 3. Shared-platform firmware

From `source/shared-platform/`:

```sh
sh scripts/test_firmware.sh
python3 scripts/check_protocol.py
python3 scripts/check_event_protocol.py
sh scripts/build_firmware.sh
sh scripts/build_sensor_nodes.sh
```

Upload the sensor module with the commands in [Sensor module](05-sensor-module.md) and the doorbell with the commands in [Bracelet and doorbell](06-bracelet-and-household.md). Play the heat-alarm buzzer at the sensor module and press the doorbell. Then upload the bracelet with the matching radio profile. The doorbell uses the household packet, so the bracelet can play medium for that press. The sensor module advertises its own pattern code.

For bracelet `52DECF4D`, build and upload with profile `nano33iot-nina3`. Other Nanos with NINA firmware 1.2.0 through 2.0.0 use `nano33iot`. Arduino's compatibility table is linked from the bracelet README in the snapshot.

## 4. iPhone

Open `source/shared-platform/ios/Smartify/Smartify.xcodeproj`, sign for your team, and run on an iPhone. Follow `docs/Bench-Guide.md` in the snapshot: connect, read device information, sync, test vibration, disconnect, and confirm the motor stops. Leave the connection idle for at least two minutes and confirm sync still works.

## 5. Android

```sh
adb install -r source/shared-platform/android/downloads/Smartify-Android.apk
```

Or rebuild with `./gradlew :app:assembleDebug` from `source/shared-platform/android/`. Scan, connect, and run the same vibration and history checks.

## 6. Browser

Open `source/shared-platform/web/Smartify-Demo.html`, or run `python3 scripts/run_demo.py --lan` from the shared-platform root. This checks the screens only. It does not check the radio.

## 7. Board files

Open `source/sensor_module/schematics/sensor_module/sensor_module.kicad_pro` in KiCad. Before ordering boards, compare the nets for U1 and U2 with the pin table in [Hardware and wiring](03-hardware-and-wiring.md).

## Host checks versus a physical bench

`scripts/test_firmware.sh` and the protocol scripts run on a computer. They do not prove motor current, radio range, or sample rate on a given Nano. The household acceptance table in `docs/Household-Alerts.md` is the physical checklist: ten doorbell presses, rapid double presses, a 15-second fire episode, three non-fire sounds, priority interruption, duplicate suppression, phone coexistence, sync, reboot, and a missing motor driver.

Copy `docs/bench/power-measurements.csv` once per board before measuring current. Measure at the battery input with USB disconnected.

`SMARTIFY_CONCURRENT_RADIO_VERIFIED` stays off until that coexistence matrix has been recorded. Capability bit 0 is the measured concurrent-reception bit. Leave it clear until then.
