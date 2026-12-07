# Sensor module

The Nano 33 IoT reads a MAX4466 microphone on A0 and an MLX90614 infrared sensor on I²C. The microphone detects a loud sound or an alarm tone near 3.5 kHz. The MLX90614 measures the temperature of the surface it faces. When several events occur, the alarm tone takes priority over heat, then loud sound.

| Part | Connections on the Nano 33 IoT |
| --- | --- |
| MAX4466 | 3.3 V, GND, OUT to A0 |
| MLX90614 | 3.3 V, GND, SDA to A4, SCL to A5 |

### Build and upload

Sensor **FF0E0E13** was tested with NINA 3 firmware and the SPI profile. From the repository root, run the following with Arduino CLI installed. Replace `SENSOR_PORT` with the sensor’s USB port from `arduino-cli board list`.

```sh
SMARTIFY_TEMPERATURE_PROFILE=nano33iot-nina3 sh firmware/sensor_module/build.sh
arduino-cli upload --profile nano33iot-nina3 --port SENSOR_PORT \
  --input-dir /tmp/smartify-temperature-build /tmp/smartify-temperature-build/staging/sensor_module
```

For a board with the earlier UART radio, run `sh firmware/sensor_module/build.sh` and upload using `--profile nano33iot`, the same input directory and sketch `firmware/sensor_module`. Both profiles pin their library versions. The SPI build also verifies the upstream ArduinoBLE sources and applies the [tested radio patch](patches) in the build directory. Set `SMARTIFY_TEMPERATURE_BUILD` to use a different output directory.

### Set a threshold from the iPhone

1. Power the sensor. Open **Home → Settings → Sensor temperature** in Smartify. Scan, select the matching sensor ID and accept pairing. On an unpaired sensor the pairing window lasts 90 seconds after startup. Serial at 115200 accepts `pair` to reopen it.
2. Choose °F or °C, enter the threshold, enable the heat rule and tap **Save**. The app displays **Saved** after the sensor confirms a flash write and the app reads the same configuration back.
3. Reconnect and compare the saved threshold with the live object temperature. The rule activates at or above the threshold and clears 2 °C below it. The app reads the maximum from the board. Older firmware allows up to 302 °F. This firmware allows up to 716 °F in increments of 0.1 °C.

### Bluetooth and tests

The sensor advertises `000` for idle, `001` for loud sound, `002` for heat and `003` for the microphone alarm tone. The iPhone checks a fresh object reading against the saved threshold. The bracelet can label a legacy `002` event as **Doorbell** in History. The [radio guide](../../docs/Radio-Formats.md) explains the overlap.

Run `sh firmware/sensor_module/test.sh` for firmware tests and `python3 apps/ios/check_temperature_protocol.py` to compare firmware packets with the Swift fixtures. Run `sh apps/ios/test_temperature_store.sh` for the app’s sensor connection and save workflow. [Final-demo evidence](../../README.md#final-demo-versions)
