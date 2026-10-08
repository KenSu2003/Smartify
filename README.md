# Smartify
Bracelet

## Arduino project

The `bracelet/` directory contains a PlatformIO project for the Arduino Nano 33
IoT.

### Build and upload

1. Install [PlatformIO](https://platformio.org/install).
2. Connect the Nano 33 IoT over USB.
3. From the repository root, enter the project directory:

   ```sh
   cd bracelet
   ```

4. Run:

   ```sh
   pio run
   pio run --target upload
   pio device monitor
   ```

The sketch tests a DRV2605L haptic controller by cycling through built-in
vibration effects every two seconds.

### Haptic controller wiring

Connect the DRV2605L breakout to the Nano 33 IoT:

| DRV2605L | Nano 33 IoT |
| --- | --- |
| SDA | A4 / SDA |
| SCL | A5 / SCL |
| VIN or 3V3 | Appropriate board supply voltage |
| GND | GND |

The controller's default I2C address is `0x5A`. Open the serial monitor at
115200 baud to see which effect is currently playing.