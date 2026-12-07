# Bench prototypes

For the four device programs, start with the [firmware table](../README.md#choose-a-board). Use these earlier implementations to reproduce individual bench tests or study a radio format.

| Prototype | When to use it |
| --- | --- |
| [Doorbell button bench](doorbell-bench/README.md) | Test switch debounce and LED timing on the original two-button breadboard. |
| [PlatformIO bracelet](bracelet-platformio/) | Flash individual motor patterns or test the early one-byte Bluetooth interface. The [flash script](bracelet-platformio/flash.sh) lists the available sketches. |
| [Acoustic tone detector](acoustic-node/README.md) | Detect the heat-alarm tone and advertise a device name. The [upload script](acoustic-node/upload_acoustic_demo.sh) supports the detector and the ESP32 heat alarm. |
| [Numbered acoustic transmitter](SmartifyAcoustic/) | Detect sound and transmit the numbered household packets read by the integrated bracelet. |
| [Phone sound classifier](phone-sound-classifier/README.md) | Run YAMNet against a microphone and print the mapped vibration code. The Android service is a scaffold. The Python demo does not send a Bluetooth command. |
