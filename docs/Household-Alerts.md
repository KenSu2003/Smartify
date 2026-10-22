# Household alerts

The unified bracelet receives doorbell, fire and sound events over BLE advertisements. It chooses a vibration, records the result and exposes it through the existing App sync interface.

## Vibration rules

| Event | Rhythm | Period | Duration | Priority |
|---|---|---:|---:|---:|
| Fire alarm | Fast | 150 ms | 5 s | 3 |
| Doorbell | Medium | 300 ms | 5 s | 2 |
| Sound detected | Slow | 600 ms | 5 s | 1 |

Each rhythm uses ERM library 1, effect 14. The motor receives GO during the first half of each cycle and STOP during the second. A higher-priority event interrupts a lower-priority one. Household events interrupt phone alerts and previews. Four events can wait; waiting events expire ten seconds after reception. Full or expired queues record **Received** without a motor request.

The journal records an event after playback ends or it is skipped. **Vibration requested** means the driver was commanded; **Interrupted** means a higher-priority household event took over. The App syncs after connection and when **Sync now** is tapped. It preserves previously synced events offline.

## Build and upload

Use Arduino CLI 1.3+ and run from the repository root:

```sh
sh scripts/test_firmware.sh
sh scripts/build_firmware.sh
sh scripts/build_sensor_nodes.sh
```

The sensor profiles pin SAMD 1.8.14 and ArduinoBLE 1.4.1. The bracelet has separate UART and SPI [radio profiles](../firmware/SmartifyBracelet/README.md#unified-bracelet-firmware); Device ID `52DECF4D` uses `nano33iot-nina3`. Build it with `SMARTIFY_FIRMWARE_PROFILE=nano33iot-nina3 sh scripts/build_firmware.sh` and use `--profile nano33iot-nina3` when uploading. All profiles reference the shared library under `firmware/libraries/SmartifySensors`. `ARDUINO_CLI` and `ARDUINO_CONFIG_FILE` select a different CLI or configuration.

Run `arduino-cli board list`. Upload each binary to the matching board, replacing its port below:

```sh
arduino-cli upload --profile nano33iot --port BRACELET_PORT --input-dir /tmp/smartify-bracelet-profile-build firmware/SmartifyBracelet
arduino-cli upload --profile nano33iot --port DOORBELL_PORT --input-dir /tmp/smartify-SmartifyDoorbell-build firmware/SmartifyDoorbell
arduino-cli upload --profile nano33iot --port ACOUSTIC_PORT --input-dir /tmp/smartify-SmartifyAcoustic-build firmware/SmartifyAcoustic
```

Use the same CLI configuration for build, upload and monitor. `SMARTIFY_FIRMWARE_BUILD` changes the bracelet output folder; `SMARTIFY_SENSOR_BUILD_ROOT` changes the parent folder for sensor outputs.

Doorbell wiring follows the Sprint 3 prototype: D2 doorbell, D4 mute, D5 buzzer, D6 green LED, D7 red LED and optional D8 event timing output. Buttons use internal pull-ups. Muting affects the local chime; every accepted doorbell press still broadcasts.

The acoustic node uses MAX4466 OUT on A0. It retains the existing Goertzel detector and thresholds from `acoustic_node` at `e89db8080b3fe2bed206b3c9460bf51775082322`. It adds generic sound broadcasts, bounded fire-hit counting and numbered events. The doorbell implementation carries forward the local Sprint 3 button and mute behavior. The existing fire-alarm board produces the audible cue detected by the acoustic node.

## Broadcast format

Manufacturer data is 24 bytes. Integers are little-endian.

| Offset | Size | Value |
|---:|---:|---|
| 0 | 2 | Development company ID `FFFF` |
| 2 | 2 | ASCII `SF` |
| 4 | 1 | Version `1` |
| 5 | 1 | Kind: `0` idle, `1` doorbell, `2` fire, `3` sound |
| 6 | 4 | Nonzero source ID |
| 10 | 8 | Nonzero random boot ID |
| 18 | 4 | Event counter; nonzero for active events |
| 22 | 2 | Zero |

The manufacturer field plus BLE flags uses 29 of 31 advertisement bytes. The legacy local name is placed in the scan response. The nodes advertise every 100 ms and accept no connections. Each doorbell press advances its counter. A sustained sound or fire episode keeps one counter and rearms after five seconds without that condition. Fire suppresses generic sound during its active interval. A new event replaces the currently advertised event. Delivery is unacknowledged; measure rapid-press loss as part of the bench run.

The receiver remembers the highest counter for the 16 most recently used source/boot pairs. Duplicate and older counters do not replay. A source restart starts a new counter space. The journal separately keeps 32 outcomes. This prototype accepts nearby Smartify broadcasts; the payload is not authenticated. Company ID `FFFF` is for development. Source enrollment and an assigned production identifier are later work.

Legacy `SMARTIFY-XXXXXXXX-000/001/002/003` names mean idle/fire/doorbell/sound. Without numbered payloads, one active episode generates one event. Idle, a different event code or ten seconds without that source rearms the compatibility path. Repeated presses within an unchanged legacy active interval merge. Updated nodes use the numbered payload instead.

## Receiver state

The receiver starts at boot and scans during phone connections. A successful scan start reports **Listening for alerts**. This describes the scan process; it does not count reachable sensors. A scan startup failure reports Recovering and retries after five seconds while the motor is idle. Sensor callbacks enqueue bounded data with their receipt time; the main loop schedules the motor. Events older than ten seconds are recorded without playback. USB output, bond writes and ANCS attribute requests wait until motor playback ends. An ordinary setup connection stays open while a household alert owns the motor; its original setup deadline still applies.

Capability bit 0 still means measured concurrent reception. Its default is clear. After the radio matrix below passes, set `SMARTIFY_CONCURRENT_RADIO_VERIFIED` to `1` in the bracelet build. The App shows that verification state in **Bracelet → Device details**. A normal phone disconnect stops its preview and phone alert; household playback continues.

## Hardware acceptance

Record board IDs, firmware commit, NINA/HCI version, iPhone/iOS, supply, motor rating and instrument setup before testing.

| Test | Procedure | Pass evidence |
|---|---|---|
| Doorbell | Press 10 times, leaving 6 s between presses | 10 medium patterns and 10 history records with the node ID |
| Rapid presses | Press twice 250 ms apart; repeat 20 times | Count transmitted, received and missed presses; measure latency |
| Fire | Play the prototype alarm; hold for 15 s; stop for 6 s and repeat | Fast pattern once per episode; two fire records |
| Sound | Use three non-fire sounds, 6 s of quiet between them | Slow pattern and one sound record for each accepted episode |
| Priority | Start sound, then doorbell, then fire | Slow → medium → fast; first two outcomes Interrupted |
| Duplicate broadcast | Leave one event broadcasting for its full hold | One vibration request and one history record |
| Phone coexistence | Repeat doorbell/fire while locked iPhone receives a call and two app notifications | Household priority holds; record latency, loss and all motor transitions |
| Sync | Sync after playback, sync again, disconnect and relaunch | Same event count; updated sync time; saved history retained |
| Local notification echo | Enable Smartify event notifications, then sync a fresh household event | Smartify notification appears on iPhone without a second vibration; another app still triggers its alert |
| Reboot | Restart source, trigger again, then restart bracelet | Source restart accepted; bracelet history break shown after its restart |
| Motor failure | Start with motor driver disconnected | Reception recorded; no Vibration requested outcome |
| Wiring and power | Inspect/solder, verify rails and common GND, run all states below | Stable supply, no resets; measured current and waveform |

The hardware team supplies the assembled boards, identifies their ports and records physical traces. The software team checks event IDs, sync data, priority and any failed cases. Use the phone-alert matrix in [Phone-Alerts.md](Phone-Alerts.md) for pairing and notification-sharing checks.

## Power measurements

Copy [power-measurements.csv](bench/power-measurements.csv) for each board. Measure at the battery input with USB power removed. Capture at least 30 seconds per steady state and ten events per transient state. Record average and peak current, supply voltage, duration, and the exported trace file.

States: bracelet scanning; paired phone idle; each vibration rhythm; incoming call; ordinary phone notification; simultaneous household/phone activity; doorbell idle/chime; acoustic idle/fire detection. ArduinoBLE 1.4.1 uses active scanning with a 20 ms interval and a 20 ms window, so the current build prioritizes reception. Measure this baseline before reducing scan duty cycle.

Energy in mWh = average current in mA × voltage in V × duration in seconds ÷ 3600. Estimate runtime only after measuring a representative mix of states and the usable battery capacity.

Implementation references: [ArduinoBLE scan implementation](https://github.com/arduino-libraries/ArduinoBLE/blob/1.4.1/src/utility/GAP.cpp), [Arduino CLI local library profiles](https://docs.arduino.cc/arduino-cli/sketch-project-file).
