# Source provenance

The integration branch was cloned from the existing private KenSu2003/Smartify repository, with base main `825fb71aac65512d92faed5fcbfbaa38529e8bf7`.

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

The motor configuration comes from `bracelet/src/main.cpp` on `bracelet@ab53f51`: Nano 33 IoT, DRV2605L, ERM, library 1, effect 14. The original repeated blocking demo is not copied over or flashed. Only its existing electrical/motor configuration is reused in the new bench adapter.

ArduinoBLE 1.4.1 and HCI.leRand usage match the team's existing doorbell prototype. The SAMD21 source word at 0x0080A00C is also used there and by the SAMD core's USB identity code. It is not authentication or a substitute for checking physical IDs.

The native iPhone project was developed in the course workspace before this integration request and copied with its tests/resources. No native project existed in the six audited branch tips; see the historical all-branch audit in ios/Smartify/Docs. The prior v13 explorer remains a bundled concept without a BLE bridge. Its included Lucide license is preserved.

## Dependency references

- [ArduinoBLE 1.4.1 source](https://github.com/arduino-libraries/ArduinoBLE/tree/1.4.1)
- [Adafruit DRV2605 library](https://github.com/adafruit/Adafruit_DRV2605_Library)
- [Arduino SAMD 1.8.14 core](https://github.com/arduino/ArduinoCore-samd/tree/1.8.14)

Exact versions are pinned in the sketch profile. HCI is an internal ArduinoBLE API: review compatibility deliberately before changing that version. Adafruit go/stop methods issue register writes; they do not measure mechanical output.
