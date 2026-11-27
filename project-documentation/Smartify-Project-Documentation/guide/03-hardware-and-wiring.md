# Hardware and wiring

Every Nano 33 IoT in this project is a 3.3 V board. Power the MAX4466 and the MLX90614 from 3.3 V. Share one ground across the microcontroller and every sensor on that board.

The ESP32 heat alarm is also wired at 3.3 V for the MLX90614. The buzzer is driven from a GPIO.

## Heat alarm

Board: ESP32-WROOM-32E. Sketch: `source/fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino`.

| MLX90614 | ESP32 |
|---|---|
| VIN | 3.3 V |
| GND | GND |
| SDA | GPIO 21 |
| SCL | GPIO 22 |

| SFM-27 | ESP32 |
|---|---|
| + | GPIO 25 |
| − | GND |

The sketch drives GPIO 25 high for the whole time the object temperature stays at or above 60 °C. If the buzzer is too quiet or draws too much current, drive it with a transistor and a resistor. The sketch itself uses a direct GPIO.

The MLX90614 default I2C address is the Adafruit library default. On a failed boot the sketch scans addresses 1–126 and prints any device it finds. A missing sensor produces a slow on/off fault tone, one second on and one second off.

## Sensor module

Board: Arduino Nano 33 IoT. Sketch: `source/sensor_module/src/sensor_module/sensor_module.ino`.

| Part | Nano 33 IoT |
|---|---|
| MAX4466 VCC | 3.3 V |
| MAX4466 GND | GND |
| MAX4466 OUT | A0 |
| MLX90614 VIN | 3.3 V |
| MLX90614 GND | GND |
| MLX90614 SDA | A4 |
| MLX90614 SCL | A5 |

If the MLX90614 is absent at boot, temperature rows stay off and the microphone still runs. Serial prints `MLX90614 missing — temp events off`.

KiCad project: `source/sensor_module/schematics/sensor_module/sensor_module.kicad_pro`.

The schematic symbols are:

| Reference | Symbol value | Part the sketch expects |
|---|---|---|
| A1 | Arduino_Nano_33_IoT_Socket | Arduino Nano 33 IoT |
| U1 | MLX90614ESF-BAA-000-TU | MLX90614 |
| U2 | 1063, library symbol `MAX4466:1063` | MAX4466 microphone board |

Open the `.kicad_pro` file in KiCad and check the copper against the pin table above before fabricating. The sketch pins are the wiring the firmware was written for. The project also includes a local footprint library, `Arduino_MountingHole.pretty`, with 1.2 mm and 3.2 mm mounting holes.

## Doorbell node

Board: Arduino Nano 33 IoT. Sketch: `source/shared-platform/firmware/SmartifyDoorbell/SmartifyDoorbell.ino`.

| Function | Pin | Electrical note |
|---|---|---|
| Doorbell button | D2 | `INPUT_PULLUP`. Pressed is LOW |
| Mute button | D4 | `INPUT_PULLUP`. Pressed is LOW |
| Buzzer | D5 | Active high. Set `ENABLE_BUZZER` to 0 to silence it |
| Green LED | D6 | On for 150 ms after an accepted press |
| Red LED | D7 | On while muted |
| Event timing pulse | D8 | High for the first 10 ms of a press. Optional measurement output |

Buttons need a 30 ms stable reading before the firmware accepts the change. A button held at power-up does not count as a press. Holding a button does not repeat.

Local chime, measured from the press: sound for 180 ms, silence until 340 ms, sound until 640 ms, then stop. Mute stops the local buzzer and does not replay the rest of the chime. The radio event is still sent.

## Bracelet

Board: Arduino Nano 33 IoT, DRV2605L, ERM motor. Sketch: `source/shared-platform/firmware/SmartifyBracelet/`.

| Signal | Connection |
|---|---|
| DRV2605L SDA | A4 |
| DRV2605L SCL | A5 |
| Ground | Common with the Nano |
| I2C address | 0x5A |

The driver is initialized as ERM, library 1, internal-trigger mode, effect 14. Confirm the driver supply against the motor's rated voltage before a long run. The firmware does not change the library's default drive voltage. Nothing vibrates at boot.

One bench bracelet is identified as Device ID `52DECF4D`. That board's NINA radio answers the SPI profile, `nano33iot-nina3`, and does not answer the UART profile. Profile choice is a compile setting. It does not rewrite the NINA firmware. See [Build and replicate](09-build-and-replicate.md).

Serial control on the bracelet, 115200 baud:

| Typed command | Effect |
|---|---|
| `status` | Repeat bench status |
| `setup` | Resume phone advertising after `exit` |
| `exit` | Pause phone access until `setup` or a restart |
| `forget` | Clear the saved phone bond and pause phone access |

`setup` is a bench command. A normal boot already advertises.

## Power and radio notes

- Do not `#include <WiFiNINA.h>` in the Nano BLE sketches. Starting Wi-Fi leaves the NINA module in Wi-Fi mode and `BLE.begin()` then fails.
- The sensor module retries `BLE.begin()` five times, 750 ms apart. Its failure text asks for direct USB power and NINA firmware 1.4.8 or newer.
- The bracelet waits 750 ms before the first radio start, retries a failed `BLE.begin()` after 750 ms, and retries a missing motor every 500 ms. The phone can connect while the motor is still reported unavailable.
- Household reception on the bracelet uses a 20 ms scan window every 100 ms so the radio can still advertise and hold a phone connection.
- If an upload reports that no device was found, double-press RESET to enter the bootloader and upload to the bootloader port.
