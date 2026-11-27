# Radio protocols

Read this before changing a UUID, a name suffix, or a packet offset. Two designs shipped, and they are not interchangeable.

## Sensor-module advertisement

Used only by `source/sensor_module/src/sensor_module/sensor_module.ino`.

| Item | Value |
|---|---|
| Local name | `SMARTIFY-` + 8 hex digits + `-` + three-digit pattern |
| Board id | 8 uppercase hex digits of the 32-bit word at `0x0080A048` |
| `000` | Idle |
| `001` | Slow pattern |
| `002` | Medium pattern |
| `003` | Fast pattern |
| Service | `19b10000-e8f2-537e-4f6c-d104768a1214` |
| Characteristic | `19b10001-e8f2-537e-4f6c-d104768a1214`, read and notify, unsigned 16-bit pattern code |
| Hold | 5000 ms after the winning row becomes false |

The name is both the device name and the advertised local name. The service is advertised. A scanner that only reads the last three digits of a household node will mislabel these packets.

## Household manufacturer packet

Used by the doorbell node and the bracelet receiver.

Advertisements are non-connectable. Manufacturer data is 24 bytes. Multi-byte integers are little-endian. The company id `FFFF` is a development id.

| Offset | Size | Value |
|---:|---:|---|
| 0 | 2 | `FF FF` |
| 2 | 2 | ASCII `S` `F` |
| 4 | 1 | Version `1` |
| 5 | 1 | Kind: `0` idle, `1` doorbell, `2` fire, `3` sound |
| 6 | 4 | Source id, nonzero |
| 10 | 8 | Boot id, nonzero |
| 18 | 4 | Event counter. Nonzero while an event is active |
| 22 | 2 | `00 00` |

A packet is rejected when the length is not 24, the header is wrong, the trailing two bytes are nonzero, the source or boot id is zero, the kind is above 3, or an active kind has a zero counter.

Flags plus this manufacturer field use 29 of the 31 advertisement bytes. The local name goes in the scan response:

| Kind | Name suffix |
|---:|---|
| 0 idle | `000` |
| 1 doorbell | `002` |
| 2 fire | `001` |
| 3 sound | `003` |

Source id for these nodes is the word at `0x0080A00C`, not the sensor-module address `0x0080A048`.

Without a numbered payload, the bracelet can still fall back to the legacy name. In that fallback, `000/001/002/003` mean idle/fire/doorbell/sound, one episode produces one event, and the episode rearms on idle, on a different code, or after 10 seconds. Updated nodes send the numbered payload, and that is the path to test.

Delivery is not acknowledged and the payload is not authenticated. Company id, enrollment, and a production identifier are later work, recorded as such in `docs/Household-Alerts.md`.

## Bracelet phone service

UUID suffix for every characteristic below: `-E8F2-537E-4F6C-D104768A1214`.

| UUID | Role |
|---|---|
| `19B20000` | Phone service |
| `19B20001` | Device information, read |
| `19B20002` | Command, write |
| `19B20003` | Result, read and notify |
| `19B20004` | Sync control |
| `19B20005` | Snapshot |
| `19B20006` | Event record |
| `19B20007` | Phone-alert status |
| `19B20008` | Encrypted master control |
| `19B20009` | Settings control |
| `19B2000A` | Settings status |
| `19B2000B` | Settings data |
| `19B2000C` | Android relay. Read, write with response, notify. 20-byte packets. A 21st byte is retained so an oversized write can be rejected |

Device information reports protocol version 1 and pattern version 2. The original commands are 20 bytes. Write the command to `19B20002` and read or subscribe to `19B20003`.

The one-byte prototype, from the older `bracelet` branch, uses service `19b20000` and a single code characteristic. Bytes `1`, `2`, and `3` are slow, medium, and fast. Byte `0` stops. The iPhone app still accepts that layout for a vibration test. It is not the unified protocol.

Preview commands for a hex editor, written to `19B20002` with response. Subscribe to `19B20003` first. Byte 16 of device information should be `02` on this firmware.

| Rhythm | Request id | 20 bytes |
|---|---:|---|
| Slow | 42 | `01 04 2a 00 00 00 00 00 00 00 01 00 00 00 00 00 00 00 00 00` |
| Medium | 43 | `01 04 2b 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00` |
| Fast | 44 | `01 04 2c 00 00 00 00 00 00 00 03 00 00 00 00 00 00 00 00 00` |

Wait for each five-second pattern to finish. Result byte 6 is `00` when the command is accepted. The same request id and the same bytes return the cached result and do not vibrate again. A new request during playback returns busy. The bench guide records that busy status as byte value `03`. Use a new, larger request id to try again.

Every field of the 20-byte layouts, including sync and settings, is tabulated in `source/shared-platform/ios/Smartify/Docs/Bracelet-BLE-Interface.md`. Android relay offsets are tabulated in `source/shared-platform/firmware/SmartifyBracelet/README.md`. Those tables are the contract. Host checks that compare C++ and Swift encodings:

```sh
python3 scripts/check_protocol.py
python3 scripts/check_event_protocol.py
sh scripts/test_firmware.sh
```

Run them from `source/shared-platform/`.

## Android relay, short form

All packets are 20 bytes, version 1.

Control: version at byte 0, operation at byte 1, little-endian request id at bytes 2–5. Operations 1 and 2 enable and disable, and bytes 6–19 must be zero. Operations 3 and 4 report an event or a removal. Byte 6 is kind (`1` call, `2` notification). Bytes 7–10 are a nonzero UID. Bytes 11–19 are zero.

Result: version, echoed operation, echoed request id, status, session enabled, accepted count, suppressed count, then zeros. Status values: OK 0, Invalid 1, Busy 2, StorageError 3, Unauthorized 4, Pending 5, Unsupported 6. Enable and disable return Pending first, then OK after the bond save is verified.

Request ids increase during one connection. Disconnect resets them. A saved enabled bond keeps phone-mode advertising across disconnect and reboot. A second phone cannot authenticate while that bond is stored. USB `forget`, then forget the device in the phone's Bluetooth settings, then pair again.
