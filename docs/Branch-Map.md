# Smartify branch map

The published branches supplied the original layout. [Final demo versions](../README.md#final-demo-versions) also include the local November 17 continuity snapshot (`df81a2a`), the November 19 iPhone and sensor working files, and the doorbell adaptation for one-button wiring. The [November 10 sensor test record](validation/2026-11-10-sensor.json) identifies the physical iPhone, sensor and restored threshold.

| GitHub branch | Where to find its work on `main` |
| --- | --- |
| `development` | The four [device programs](../firmware), [native apps](../apps), board schematics, build scripts and hardware guides. |
| `feat/shared-platform-demo` | The [bracelet](../firmware/bracelet), [doorbell](../firmware/doorbell), [mobile apps](../apps), [browser demo](../demos/web) and [numbered acoustic transmitter](../prototypes/SmartifyAcoustic). Includes the iPhone alarm-during-sync fix. |
| `feat/iphone-bracelet-link` | The original iPhone Bluetooth link evolved into the [iPhone app](../apps/ios/Smartify) and [bracelet firmware](../firmware/bracelet). |
| `sensor_module` | [Sound and temperature firmware, wiring and KiCad files](../firmware/sensor_module). |
| `fire-alarm` | [ESP32 heat alarm and serial test](../firmware/fire_alarm). |
| `acoustic_node` and `acoustic_demo` | [Tone detector and upload helper](../prototypes/acoustic-node). The two branch tips contain the same detector. The helper also targets the ESP32 heat alarm. |
| `doorbell-node` | [Original doorbell bench sketch and host tests](../prototypes/doorbell-bench). |
| `bracelet` | [PlatformIO bracelet sketches and flash tools](../prototypes/bracelet-platformio). |
| `feat/phone-sound-classifier` | [MediaPipe/YAMNet prototype](../prototypes/phone-sound-classifier), including the label map, Python runner and Android service scaffold. |
