# Hardware handoff: iPhone ↔ bracelet foundation

This contract covers discovery, DeviceInfo, three vibration rhythms and command results. Build `bracelet` for the app. It integrates the rhythms from `bracelet@6d475eb` with the phone and event-sync interfaces. Physical motor and radio tests are next.

## First integration milestone

The iPhone discovers the explicitly advertised bracelet service, the user selects a bracelet, the app subscribes to Result and reads DeviceInfo, then enables **Test vibration** only when supported. One tap writes one PREVIEW command. The app shows acceptance only after the matching application Result. The team then verifies the motor physically.

The firmware team owns peripheral advertising, characteristics, validation, application Result, the finite motor scheduler and recovery to sensor reception. The phone project owns discovery/selection, subscription/read validation, request correlation, timeout, foreground lifecycle and English UI. The matching bench implementation is in `bracelet`. The hardware team handles hardware confirmation, the physical setup gesture, motor measurement and sensor recovery. See [current handoff](../../../../docs/Hardware-Handoff.md).

## GATT interface

Full suffix: `-E8F2-537E-4F6C-D104768A1214`. All values below are **20 bytes**, little-endian for integers. Encode each value as a fixed-length binary packet.

| UUID | Role | Required properties |
|---|---|---|
| `19B20000-E8F2-537E-4F6C-D104768A1214` | Bracelet phone service | Advertise this service UUID during phone setup |
| `19B20001-E8F2-537E-4F6C-D104768A1214` | DeviceInfo | Read |
| `19B20002-E8F2-537E-4F6C-D104768A1214` | Command | Write with response |
| `19B20003-E8F2-537E-4F6C-D104768A1214` | Result | Read + Notify |
| `19B20004-E8F2-537E-4F6C-D104768A1214` | Sync Control | Write with response |
| `19B20005-E8F2-537E-4F6C-D104768A1214` | Sync Snapshot | Read |
| `19B20006-E8F2-537E-4F6C-D104768A1214` | Sync Event | Read |
| `19B20007-E8F2-537E-4F6C-D104768A1214` | Phone-alert status | Read + Notify |
| `19B20008-E8F2-537E-4F6C-D104768A1214` | Phone-alert control | Encrypted write with response |

See the [event packet layouts](../../../../docs/Event-Sync.md). The unified image also exposes three encrypted [settings characteristics](../../../../docs/Bracelet-Alert-Settings.md). The app also accepts older firmware without the three sync characteristics.

The app scans the `19B20000` phone service and validates the DeviceInfo role and fields. The device name helps the user select a bracelet. UUIDs and source IDs identify devices; phone-alert control requires the saved phone bond. See [phone-alert packets and pairing](../../../../docs/Phone-Alerts.md).

## DeviceInfo

| Offset | Bytes | Field | Required value |
|---:|---:|---|---|
| 0 | 1 | protocolVersion | `1` |
| 1 | 1 | role | `3` (bracelet) |
| 2 | 4 | sourceID | Stable, nonzero bracelet identity |
| 6 | 8 | bootSession | Nonzero boot identity; change on every reboot |
| 14 | 2 | capabilities | Bit 0: verified concurrent sensor reception; bit 1: finite PREVIEW implemented; bit 2: phone-alert interface |
| 16 | 1 | patternVersion | `3` (distinct rhythms), with older `1` and `2` also supported |
| 17 | 1 | mode | `1` Normal, `2` Setup, `3` Recovering, `4` Phone alerts |
| 18 | 2 | reserved | Zero |

**Bit 1 enables finite preview.** Bit 0 represents concurrent sensor reception and requires testing on the installed Nano/NINA stack before it is enabled. The current bench value is `0x0006`: preview supported, concurrent reception awaiting measurement. Unknown bits are rejected by this app version. Coordinate changes in both codebases before adding bits or changing the pattern version.

The app permits PREVIEW in Setup or Phone alerts mode with bit 1 set. Normal/Recovering can be read but cannot be tested. The App displays the receiver state from event sync. Device details shows concurrent reception as awaiting a hardware test while bit 0 is clear. Sensor scanning continues when setup ends; phone advertising stops until the next setup request or persistent phone mode.

Example, ID `12345678`, boot session `0807060504030201`, setup/preview enabled:

```text
01 03 78 56 34 12 01 02 03 04 05 06 07 08 02 00 02 02 00 00
```

## Commands: manual and alarm preview

| Offset | Bytes | Field | Value for this milestone |
|---:|---:|---|---|
| 0 | 1 | protocolVersion | `1` |
| 1 | 1 | operation | `4` (manual PREVIEW) or `7` (ALARM_PREVIEW) |
| 2 | 4 | requestID | Nonzero; never reused within a connection |
| 6 | 4 | expectedConfigRevision | `0`; ignored for PREVIEW |
| 10 | 4 | value | `1` Slow, `2` Medium, `3` Fast |
| 14 | 4 | auxiliary | `0` |
| 18 | 2 | reserved | `0` |

Example request 42:

```text
01 04 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00
```

Manual tests use PREVIEW. Smartify alarms use ALARM_PREVIEW when the settings interface is available; this lets the firmware honor the saved alarm switch and cancel alarm-owned playback independently. SYNC_TIME, SET_ALARM, CANCEL_ALARM, FINISH_SETUP and ENROLL_NODE are future operations. PREVIEW leaves configuration and revision unchanged. Disconnect ends ordinary setup; enabled phone-alert mode resumes advertising.

### Pattern version 3

**Test vibration** sends value 2 for the paired doorbell rhythm. The [firmware table](../../../../firmware/bracelet/README.md#patterns-and-interface) gives the timing for all three preview values. The wire layout stays the same.

### Older bracelets with pattern version 2

| Value | Rhythm | Cycle | GO window in each cycle | Total |
|---:|---|---:|---:|---:|
| 1 | Slow | 600 ms | First 300 ms | 5 s |
| 2 | Medium | 300 ms | First 150 ms | 5 s |
| 3 | Fast | 150 ms | First 75 ms | 5 s |

All rhythms use DRV2605L effect 14, ERM and library 1. Playback starts with GO and ends at five seconds, including a partial final pulse where needed. A delayed loop skips missed cycles and resumes the current phase without a burst of old pulses. Measure the physical waveform before mapping these rhythms to household events or changing teaching animations.

**Test vibration** sends value 2. The Swift codec can send all three values. Pattern version 1 supports only value 2 and retains its original GO/STOP offsets of 0/150/300/450 ms. The current app reads versions 1, 2 and 3.

The prototype's one-byte/ASCII characteristic at `19B20001` is now read-only DeviceInfo. Send the full 20-byte command to `19B20002`. Value 0 is INVALID; disconnect or exit setup to stop. A new request during playback returns BUSY. An identical duplicate returns its cached Result without restarting playback.

Use a nonblocking elapsed-time scheduler. Validate the full packet and mode before actuation. Accept one preview at a time. Return BUSY during a higher-priority household alert or another active preview; household alerts take priority. On disconnect, stop the preview and close setup. The sensor scan continues through phone disconnect. An accepted Result records command acceptance even if the preview is later interrupted.

## Result

| Offset | Bytes | Field | Meaning |
|---:|---:|---|---|
| 0 | 1 | protocolVersion | `1` |
| 1 | 1 | operation | Echo `4` |
| 2 | 4 | requestID | Echo the command's ID |
| 6 | 1 | status | `0` OK, `1` INVALID, `2` CONFLICT, `3` BUSY, `4` CLOCK_INVALID, `5` STORAGE_ERROR, `6` UNSUPPORTED |
| 7 | 1 | clockValid | `0` or `1` |
| 8 | 4 | configRevision | Current revision; unchanged by PREVIEW |
| 12 | 4 | alarmUTC | Authoritative alarm; zero if none |
| 16 | 4 | currentUTC | Current clock; zero if invalid |

An initial readable Result may be all zero until the first command. The app subscribes but does not read/accept that initial value. For a valid command, update the stored Result and notify. Discard packets whose length is not 20 bytes or whose request ID is zero. For a 20-byte packet with a nonzero ID, return INVALID for invalid fields or UNSUPPORTED for an unknown operation. Validate before starting motor output. Clock and configuration fields retain their protocol positions and are zero in this firmware.

Accepted request 42, no clock or alarm:

```text
01 04 2a 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00
```

Busy request 42:

```text
01 04 2a 00 00 00 03 00 00 00 00 00 00 00 00 00 00 00 00 00
```

OK means **accepted by firmware**. After receiving the matching Result, the phone says “Request accepted. Feel your bracelet for the vibration.” Physical output is checked at the bracelet. A successful GATT write callback confirms delivery to the characteristic.

## Timing, deduplication and recovery

- Advertising must be active before phone scanning; scan window is 10 s. Connection, discovery, subscription and DeviceInfo share a 12 s deadline.
- Only one phone command is pending at a time. Result deadline is 3 s from submission, using the phone's monotonic clock.
- Each PREVIEW requires a manual tap and a new request ID. A timeout leaves the result unconfirmed.
- Firmware caches the last eight results per connection. Request IDs must increase monotonically; older evicted IDs are INVALID. Same ID + identical bytes returns the cached Result without another vibration. Same ID + different bytes returns INVALID without actuation. Resolve duplicates before other state checks.
- Clear command and notification state on disconnect or reboot. Preview requests are connection-local. Generate a new bootSession after reboot.
- Disconnect, radio shutdown, backgrounding without phone alerts, or a malformed Result clears readiness and leaves a pending request unconfirmed. A three-second Result timeout marks the request unconfirmed while the BLE connection can remain active. Results with a different request ID are ignored. Setup sessions reconnect from the app after backgrounding. Enabled phone-alert sessions stay connected.
- The unified firmware advertises after startup and disconnect. App access has no setup time limit and remains available with phone alerts off. USB `exit` pauses access until `setup` or a restart. Measure recovery and simultaneous sensor reception on the installed radio profile.

## Hardware integration checklist

The service, codec, validation and scheduler are implemented. Use the [current handoff](../../../../docs/Hardware-Handoff.md) for ownership and integration order.

1. Confirm installed Nano 33 IoT, NINA firmware, ArduinoBLE version and driver wiring. Record the exact versions.
2. Flash the supplied firmware and verify DeviceInfo before testing the motor.
3. Verify advertising after startup and disconnect, including on battery power.
4. Inject valid, duplicate and invalid commands; check Result IDs, duplicate handling and BUSY behavior.
5. Measure motor output and disconnect stopping. Verify a connection beyond two minutes, sensor recovery and household-alert priority.
6. Measure the pattern and test alongside the phone app. Push firmware through the team's normal GitHub process with evidence and the agreed protocol version.

## Joint bench acceptance

| Check | Expected evidence |
|---|---|
| Fresh scan/connect | Correct advertised service; selected physical bracelet ID matches DeviceInfo |
| Missing/wrong service or malformed info | No ready state; no motor command |
| Notify rejected or connection handshake stalls | Clear connection failure within 12 s |
| Single tap | Exactly one 20-byte request; matching Result; measured finite motor output |
| Write acknowledged but notification suppressed | Unconfirmed after 3 s; no automatic second write |
| Duplicate same-ID injection | Cached result, one physical actuation total |
| Same ID/different payload | INVALID, no additional actuation |
| Busy/higher-priority alert | BUSY or documented preemption, no unbounded queue |
| Disconnect, Bluetooth off, firmware reboot | No replay; active playback stops on disconnect. Setup ends in Recovering. Enabled phone mode resumes advertising. |
| App background | Setup disconnects. Enabled phone mode keeps its connection. |
| Normal/recovering mode or missing bit 1 | Device info readable; vibration test disabled |
| Setup with bit 0 absent | Unavailable status visible. Bench image stops in Recovering after setup; restored household reception is a future integrated-firmware criterion. |

Record serial logs, exact request/result bytes, firmware commit, phone/iOS version, measured motor duration and recovery timing. Native simulator tests cover app behavior only.

## Apple implementation references

The app follows service-filtered [Core Bluetooth scanning](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:)), [write-with-response semantics](https://developer.apple.com/documentation/corebluetooth/cbperipheral/writevalue(_:for:type:)), and a separately subscribed application Result. The offline concept explorer uses [WKWebView local file loading](https://developer.apple.com/documentation/webkit/wkwebview/loadfileurl(_:allowingreadaccessto:)). Native screens handle BLE commands.
