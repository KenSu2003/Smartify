# Raul handoff: iPhone ↔ bracelet foundation

**Status: implemented in the iPhone app and the matching phone-link bench firmware on this development branch; hardware validation pending.** The original bracelet head `ab53f51` does not implement this service. This document narrows the October 16 system proposal to discovery, DeviceInfo and one finite vibration. It does not imply that phone configuration, sensor coexistence or motor timing has been validated on hardware.

## First integration milestone

The iPhone discovers the explicitly advertised bracelet service, the user selects a bracelet, the app subscribes to Result and reads DeviceInfo, then enables **Test vibration** only when supported. One tap writes one PREVIEW command. The app shows acceptance only after the matching application Result. The team then verifies the motor physically.

Raul owns peripheral advertising, characteristics, validation, application Result, the finite motor scheduler and recovery to sensor reception. The phone project owns discovery/selection, subscription/read validation, request correlation, timeout, foreground lifecycle and English UI. The matching bench implementation is in `firmware/SmartifyBracelet`; no hardware was flashed. Raul still owns hardware confirmation, the physical setup gesture, motor measurement and sensor recovery. See [current handoff](../../../docs/Raul-Handoff.md).

## GATT interface

Full suffix: `-E8F2-537E-4F6C-D104768A1214`. All values below are **20 bytes**, little-endian for integers. Use fixed-length binary values, not strings/JSON.

| UUID | Role | Required properties |
|---|---|---|
| `19B20000-E8F2-537E-4F6C-D104768A1214` | Bracelet phone service | Advertise this service UUID during phone setup |
| `19B20001-E8F2-537E-4F6C-D104768A1214` | DeviceInfo | Read |
| `19B20002-E8F2-537E-4F6C-D104768A1214` | Command | Write with response |
| `19B20003-E8F2-537E-4F6C-D104768A1214` | Result | Read + Notify |

The phone never scans the separate `19B10000` sensor service. A readable name such as `Smartify Bracelet` helps selection but is not identity validation. The app validates DeviceInfo role and fields. UUID/name/source ID are **not authentication**; use controlled lab setup and agree physical enrollment/pairing before wider use.

## DeviceInfo

| Offset | Bytes | Field | Required value |
|---:|---:|---|---|
| 0 | 1 | protocolVersion | `1` |
| 1 | 1 | role | `3` (bracelet) |
| 2 | 4 | sourceID | Stable, nonzero bracelet identity |
| 6 | 8 | bootSession | Nonzero boot identity; change on every reboot |
| 14 | 2 | capabilities | Bit 0: verified concurrent sensor reception; bit 1: finite PREVIEW implemented |
| 16 | 1 | patternVersion | `1` |
| 17 | 1 | mode | `1` Normal, `2` Setup, `3` Recovering |
| 18 | 2 | reserved | Zero |

**Capability bit 1 is newly proposed by this increment.** Bit 0 comes from the earlier proposal. Do not claim bit 0 until concurrency is demonstrated on the installed Nano/NINA stack. The baseline bench value is `0x0002`: preview supported, concurrent reception unavailable. Unknown bits are rejected by this app version. Coordinate changes in both codebases before adding bits or changing the pattern version.

The app permits PREVIEW only in Setup mode with bit 1 set. Normal/Recovering can be read but cannot be tested. Without bit 0, the app labels household alerts as unavailable during phone setup. The bench firmware implements bounded setup, but has no sensor receiver to recover. It stops in Recovering with advertising off; production sensor recovery remains pending. The app does not provide the recovery mechanism.

Example, ID `12345678`, boot session `0807060504030201`, setup/preview enabled:

```text
01 03 78 56 34 12 01 02 03 04 05 06 07 08 02 00 01 02 00 00
```

## Command: PREVIEW only

| Offset | Bytes | Field | Value for this milestone |
|---:|---:|---|---|
| 0 | 1 | protocolVersion | `1` |
| 1 | 1 | operation | `4` (PREVIEW) |
| 2 | 4 | requestID | Nonzero; never reused within a connection |
| 6 | 4 | expectedConfigRevision | `0`; ignored for PREVIEW |
| 10 | 4 | value | `2` (doorbell pattern) |
| 14 | 4 | auxiliary | `0` |
| 18 | 2 | reserved | `0` |

Example request 42:

```text
01 04 2a 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00
```

This app does not send SYNC_TIME, SET_ALARM, CANCEL_ALARM, FINISH_SETUP or ENROLL_NODE. PREVIEW must not persist configuration or advance its revision. Disconnect ends phone setup in this increment.

Suggested pattern-version-1 doorbell envelope: **150 ms on → 150 ms off → 150 ms on → stop** (450 ms total). This is a proposed target, not a measured property of the existing hardware. Current bracelet code uses DRV2605L effect 14 and blocking delays; calling `go()` followed by a delay does not prove that the motor runs for that duration. Raul must choose and measure a driver sequence or real-time mode that implements the envelope, then freeze the mapping together with the app's teaching data. Do not claim that the existing v13 visual previews already represent a measured physical waveform.

Use a nonblocking elapsed-time scheduler. Validate the full packet and mode before actuation. Never queue repeated previews indefinitely. Return BUSY during a higher-priority household alert or another active preview; household alerts take priority. On disconnect, stop a preview and recover sensor reception without waiting for a phone command. A stopped/interrupted preview can still have an earlier accepted Result; acceptance is not completion.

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

An initial readable Result may be all zero until the first command. The app subscribes but does not read/accept that initial value. For a valid command, update the stored Result and notify. Malformed packets with no recoverable valid ID may be rejected without a correlated Result; they must never activate the motor. Clock/config fields are retained for protocol compatibility; this increment does not expose them as alarm state.

Accepted request 42, no clock or alarm:

```text
01 04 2a 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00
```

Busy request 42:

```text
01 04 2a 00 00 00 03 00 00 00 00 00 00 00 00 00 00 00 00 00
```

OK means **accepted by firmware**, not physical motor completion, wearer perception or user acknowledgment. The phone says “Request accepted. Check the bracelet for vibration.” A GATT write callback alone never produces this message.

## Timing, deduplication and recovery

- Advertising must be active before phone scanning; scan window is 10 s. Connection, discovery, subscription and DeviceInfo share a 12 s deadline.
- Only one phone command is pending at a time. Result deadline is 3 s from submission, using the phone's monotonic clock.
- No automatic PREVIEW retries. This deliberately narrows the prior generic configuration-retry proposal to avoid duplicate motor actuation. A new manual tap uses a new ID.
- Firmware caches the last eight results per connection. Request IDs must increase monotonically; older evicted IDs are INVALID. Same ID + identical bytes returns the cached Result without another vibration. Same ID + different bytes returns INVALID without actuation. Resolve duplicates before other state checks.
- Drop notification/command state on disconnect or reboot. Never replay persisted PREVIEW requests. Update bootSession after reboot.
- A lost connection, radio shutdown, backgrounded app, invalid response or timeout cannot report success. Phone backgrounding cancels setup; there is no background BLE entitlement or automatic reconnect.
- Enforce the earlier proposal's setup limits: 30 s of command inactivity or 60 s total, whichever comes first. Status reads do not extend the window. Recovery and any setup-entry gesture must be implemented and documented by Raul; the proposed recovery target is 10 s in the measured bench environment.

## Raul's original integration checklist

Steps 2–5 now have a compiled bench implementation (excluding actual sensor recovery). The [current handoff](../../../docs/Raul-Handoff.md) identifies what remains.

1. Confirm installed Nano 33 IoT, NINA firmware, ArduinoBLE version, driver wiring and physical setup-entry method. Record the exact versions.
2. Add service/characteristics and 20-byte encoding with byte-vector tests. DeviceInfo should be testable before the motor is enabled.
3. Advertise only the bracelet phone service during bounded setup. Confirm the bracelet's central/peripheral transition; do not claim concurrency from library support alone.
4. Parse and validate PREVIEW, return matching Result, add duplicate suppression and BUSY behavior.
5. Implement finite nonblocking motor output, stop-on-disconnect, timeout recovery and household-alert priority.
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
| Disconnect, Bluetooth off, app background, firmware reboot | Bench image: no replay, preview stops, advertising ends in Recovering. Sensor reception recovery is a future integrated-firmware criterion. |
| Normal/recovering mode or missing bit 1 | Device info readable; vibration test disabled |
| Setup with bit 0 absent | Unavailable status visible. Bench image stops in Recovering after setup; restored household reception is a future integrated-firmware criterion. |

Record serial logs, exact request/result bytes, firmware commit, phone/iOS version, measured motor duration and recovery timing. Native simulator tests cover app behavior only.

## Apple implementation references

The app follows service-filtered [Core Bluetooth scanning](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:)), [write-with-response semantics](https://developer.apple.com/documentation/corebluetooth/cbperipheral/writevalue(_:for:type:)), and a separately subscribed application Result. The offline concept explorer uses [WKWebView local file loading](https://developer.apple.com/documentation/webkit/wkwebview/loadfileurl(_:allowingreadaccessto:)); it has no BLE bridge.
