# Source provenance

The integration branch was cloned from the existing private Smartify repository, with base main `825fb71aac65512d92faed5fcbfbaa38529e8bf7`.

## Remote branch heads at clone time

```text
origin 825fb71aac65512d92faed5fcbfbaa38529e8bf7
origin/acoustic_demo b9deeabff7c1917c32e0f24d019d62b9c8a5405b
origin/acoustic_node e89db8080b3fe2bed206b3c9460bf51775082322
origin/bracelet ab53f5198322960224c2cc638881c3ef86713c1d
origin/doorbell-node 0116c73a0743027de88a185d5ce43410ed9eb30a
origin/fire-alarm 2a0ac4a2724c931a7be7559d3b74abe101a7fb1a
origin/main 825fb71aac65512d92faed5fcbfbaa38529e8bf7
```

The motor configuration comes from `bracelet/src/main.cpp` on `bracelet@ab53f51`: Nano 33 IoT, DRV2605L, ERM, library 1, effect 14. The bench adapter reuses that configuration with a nonblocking scheduler.

The October 20 integration incorporates the three rhythms from `bracelet/src/ble_patterns.ino`, introduced in `b21bfe6` and renamed in `6d475eb`: 600/300/150 ms periods, half-cycle trigger windows and five-second playback. The unified sketch retains its six phone characteristics, cached Results, setup deadlines and event journal. It keeps the existing driver initialization; drive-voltage calibration remains a hardware task. New requests during playback return BUSY, and disconnect stops playback.

ArduinoBLE 1.4.1 and HCI.leRand usage match the team's existing doorbell prototype. The SAMD21 source word at 0x0080A00C is also used there and by the SAMD core's USB identity code. Enrollment should check the physical ID and handle collisions.

The October 21 startup update incorporates the radio-first initialization, 750 ms radio startup/retry spacing and 500 ms motor retry spacing from `bracelet@d834341`. Retries run from the main loop. The unified sketch keeps its USB diagnostics and phone connection available during motor recovery, and does not play the prototype's startup buzz. The standalone NINA version-check program and PlatformIO configuration are in `prototypes/bracelet-platformio/`; this sketch uses its pinned Arduino CLI profile.

The iPhone compatibility path follows `bracelet@d834341:bracelet/src/ble_patterns.cpp`: service `19b20000`, code characteristic `19b20001`, one-byte values 1/2/3 for slow/medium/fast and 0 for stop. It validates the readable code before enabling vibration. A successful write is shown as **Command sent**. Device information, command results and event sync use the unified firmware's separate characteristics.

The native iPhone project was developed in the course workspace before this integration request and copied with its tests/resources. The six audited prototype branches predate the native project; see the historical all-branch audit in apps/ios/Smartify/Docs. The prior v13 explorer remains a bundled concept without a BLE bridge. Its included Lucide license is preserved.

## Dependency references

- [ArduinoBLE 1.4.1 source](https://github.com/arduino-libraries/ArduinoBLE/tree/1.4.1)
- [Adafruit DRV2605 library](https://github.com/adafruit/Adafruit_DRV2605_Library)
- [Arduino SAMD 1.8.14 core](https://github.com/arduino/ArduinoCore-samd/tree/1.8.14)

Exact versions are pinned in the sketch profile. HCI is an internal ArduinoBLE API. Check compatibility when updating that dependency. Adafruit go/stop methods issue register writes. Measure motor output separately.
