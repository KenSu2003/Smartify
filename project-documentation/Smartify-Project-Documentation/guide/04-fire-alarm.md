# Fire alarm

Branch `fire-alarm`, commit `2a0ac4a2724c931a7be7559d3b74abe101a7fb1a`.

This board is a heat alarm. It measures infrared object temperature and turns a buzzer on. It does not detect smoke, it does not use Bluetooth, and it is not a certified fire detector. The sensor module is tuned to the tone this buzzer makes.

## Files

| File | Use |
|---|---|
| `source/fire-alarm/fire-alarm/README.md` | Short wiring note from the branch |
| `source/fire-alarm/fire-alarm/fire_alarm/fire_alarm.ino` | Firmware to upload |
| `source/fire-alarm/fire-alarm/serial_test/serial_test.ino` | Use this first if Serial Monitor stays blank |

## Behavior

Serial rate is 115200. After reset the sketch waits 1.5 seconds, prints the pin map, scans the I2C bus, and starts the MLX90614.

Every 500 ms it reads ambient and object temperature. The alarm is on when object temperature is greater than or equal to `ALARM_TEMP_C`, which is 60.0 °C. While the alarm is on, GPIO 25 stays high. When the object cools below 60 °C, the buzzer turns off.

`BEEP_ON_MS` and `BEEP_OFF_MS` are still declared as 200. The beep loop that used them is commented out. Commit `2a0ac4a` made that change because chopped beeps confused the sensor module's tone detector. Leave the buzzer continuous if the goal is still for the Nano to recognize the tone.

A missing or unread sensor does not trip the heat threshold. The sketch keeps scanning I2C every 2 seconds and toggles the buzzer once per second so the fault is audible.

Point the MLX90614 at the surface you care about. Distance and emissivity change the reading. Change `ALARM_TEMP_C` only after measuring that surface.

## Upload

1. Install the Arduino IDE or Arduino CLI and add ESP32 board support.
2. Install **Adafruit MLX90614 Library** from the Library Manager. The sketch uses `Adafruit_MLX90614` and `Wire`.
3. Open `fire_alarm.ino`.
4. Select the ESP32-WROOM-32E board and its serial port. The serial-test sketch was checked as **ESP32 Dev Module** with **USB CDC On Boot: Disabled**.
5. Upload. Open Serial Monitor at 115200 and press the EN button.

A working boot prints `=== fire_alarm boot ===`, the I2C scan, `MLX90614 OK.`, and then lines of the form `Ambient: 25.0 C | Object: 24.0 C | Alarm: off`.

## If Serial Monitor is blank

Upload `serial_test.ino` instead.

- Board: ESP32 Dev Module
- USB CDC On Boot: Disabled
- Port: the `usbserial` port, not a Bluetooth port
- Monitor: 115200

After EN, the test prints `hello from ESP32` and `ping` once per second. Many dev kits also blink GPIO 2. If that test is silent, fix the port and the USB-CDC setting before debugging the temperature sketch.

## How it connects to the rest of Smartify

The SFM-27 is an active buzzer. On the bench it showed a peak near 3500 Hz, with 3500 Hz scores often between 200 and 300. Both Nano detectors use that fact:

- Fire band: 2800 Hz through 4200 Hz
- Target bin: 3500 Hz
- Hard accept: 3500 Hz score above 300
- Quiet reject: peak-to-peak amplitude below 40

Build the heat alarm and the listening node as a pair. Changing the buzzer part changes the frequency the Nano is looking for.
