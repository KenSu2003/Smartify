# Bracelet and doorbell

Branch `feat/shared-platform-demo`, commit `3d87afbe9f6c3734ff331bc7c1d259ae2522a4a4`.

The doorbell broadcasts with `firmware/libraries/SmartifySensors`. The bracelet scans, vibrates, and talks to a phone. Sound and temperature sensing is [the sensor module](05-sensor-module.md). Wiring is in [Hardware and wiring](03-hardware-and-wiring.md). Packet bytes are in [Radio protocols](08-protocols.md).

## Doorbell node

Files: `SmartifyDoorbell.ino` and `ButtonLogic.h` under `source/shared-platform/firmware/SmartifyDoorbell/`.

Each accepted press calls `wireless.press`. That always allocates a new event, muted or not. Local outputs are in the wiring chapter. `ENABLE_BUZZER` defaults to 1. Serial lines are `DOORBELL event=<count>`, `SOUND MUTED`, and `SOUND ON`.

## Shared event rules

Implemented in `SensorEvents.h`.

| Rule | Value |
|---|---|
| Doorbell kind | 1 |
| Fire kind | 2 |
| Sound kind | 3 |
| Idle kind | 0 |
| New event | Increment the counter, then advertise the new kind |
| Counter saturation | If the counter is already `UINT32_MAX`, the packet kind is cleared and no new id is issued |
| Fire hold | While fire was seen within the last 5000 ms, sound is not emitted |
| Sound rearm | A sound episode can emit again after 5000 ms |
| Return to idle | 5000 ms after the last emit, kind becomes 0. The counter value remains |
| Advertisement interval argument | `BLE.setAdvertisingInterval(160)`, which is 100 ms in ArduinoBLE's 0.625 ms units |
| Connections | `BLE.setConnectable(false)` |
| Boot id | 8 random bytes from `HCI.leRand`. All-zero boot id aborts startup |

The legacy name is built as `SMARTIFY-<source as 8 hex digits>-<code>` where doorbell is `002`, fire is `001`, sound is `003`, and idle is `000`. That mapping is the opposite of the sensor-module pattern codes. The name is in the scan response. The 24-byte payload is the advertisement manufacturer data.

## Bracelet behavior

Sketch directory: `source/shared-platform/firmware/SmartifyBracelet/`. The long upload notes are `firmware/SmartifyBracelet/README.md` inside the snapshot.

At boot the bracelet advertises the phone service, then scans for household broadcasts. It does not vibrate during startup.

Household playback:

| Event | Rhythm | Priority |
|---|---|---|
| Fire | Fast, 150 ms | 3 |
| Doorbell | Medium, 300 ms | 2 |
| Sound | Slow, 600 ms | 1 |

A higher-priority household event interrupts a lower-priority one. Household playback also interrupts a phone alert and a manual preview. Up to four events can wait. A waiting event older than 10 seconds is recorded as received and is not played. The journal stores 32 outcomes. Manual test vibrations are not written into that journal.

The receiver remembers the highest counter for the 16 most recent source and boot-id pairs. An older or duplicate counter does not play again. A node restart has a new boot id, so its counter space starts over.

Phone connection stays up with no setup time limit. Disconnect stops phone playback. Household playback continues. USB `exit` is the command that pauses phone advertising.

One bracelet alarm can be stored in firmware and can fire while the phone is disconnected. After the bracelet loses power, the phone has to connect again and sync the clock. Repeating bracelet alarms are not in this commit. The procedure is `source/shared-platform/docs/Bracelet-Wake-Alarm.md`.

Phone alerts, after the user opts in:

- iPhone uses ANCS. The bracelet stores one phone bond.
- Android uses the encrypted relay characteristic and sends a category plus a session id.
- Calls can preempt an ordinary phone notification.
- Doorbell, sound, fire, and Smartify alarms have separate enable switches, stored for the paired phone.
- A repeated notification UID is filtered. A burst is coalesced.

The full byte layouts for those features are in the snapshot:

- `ios/Smartify/Docs/Bracelet-BLE-Interface.md`
- `docs/Phone-Alerts.md`
- `docs/Bracelet-Alert-Settings.md`
- `docs/Event-Sync.md`

## Build order

From `source/shared-platform/`, with Arduino CLI 1.3 or newer:

```sh
sh scripts/test_firmware.sh
sh scripts/build_firmware.sh
sh scripts/build_sensor_nodes.sh
```

The default bracelet profile is `nano33iot`. For the bench bracelet `52DECF4D`:

```sh
SMARTIFY_FIRMWARE_PROFILE=nano33iot-nina3 sh scripts/build_firmware.sh
```

Upload commands, replacing the ports:

```sh
arduino-cli upload --profile nano33iot --port BRACELET_PORT \
  --input-dir /tmp/smartify-bracelet-profile-build firmware/SmartifyBracelet
arduino-cli upload --profile nano33iot --port DOORBELL_PORT \
  --input-dir /tmp/smartify-SmartifyDoorbell-build firmware/SmartifyDoorbell
```

Use `--profile nano33iot-nina3` for the SPI bracelet, and use that same profile for its build and its upload. `SMARTIFY_FIRMWARE_BUILD` changes the bracelet output directory. `SMARTIFY_SENSOR_BUILD_ROOT` changes the parent directory of the node outputs.

Pinned versions used by those scripts:

| Profile | Core and libraries |
|---|---|
| `nano33iot` | SAMD 1.8.14, ArduinoBLE 1.4.1, DRV2605 1.2.4, BusIO 1.17.4, FlashStorage 1.0.0. Radio over UART. NINA firmware 1.2.0 through 2.0.0 |
| `nano33iot-nina3` | ArduinoBLE 2.1.0, Arduino_SpiNINA 0.0.2, SPI. NINA firmware 3.0.0 or later |
| Sensor nodes | SAMD 1.8.14, ArduinoBLE 1.4.1 |

The first build needs network access so Arduino CLI can download those exact libraries.
