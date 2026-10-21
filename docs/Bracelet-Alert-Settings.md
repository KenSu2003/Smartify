# Bracelet alert settings interface

This optional interface adds call, app, household and alarm vibration controls to the existing paired phone-alert mode. Existing characteristics and DeviceInfo bytes stay unchanged. Detect all three new characteristics before using it. Integers are little-endian; packet version is 1.

## Characteristics

Use suffix `-E8F2-537E-4F6C-D104768A1214`.

| UUID prefix | Access | Purpose |
|---|---|---|
| `19B20009` | Encrypted write with response | 20-byte control |
| `19B2000A` | Encrypted read/notify | 20-byte status |
| `19B2000B` | Encrypted read | 20-byte selected record chunk |

Controls require the authenticated bonded phone. Subscribe to status, then read it. Serialize controls with event sync, master-switch changes and vibration previews. Each control uses a positive, increasing request ID in the current connection. An identical duplicate returns the previous result; changed or older requests are rejected.

## Control packet

Bytes 0–5: version, operation, request ID (u32). Bytes 6–19 contain the arguments below. Unused bytes are zero.

| Operation | Value | Arguments |
|---|---:|---|
| Select catalog record | 1 | Index u16 at 6 |
| Select blocked app | 2 | Index u16 at 6 |
| Read selected chunk | 3 | Byte offset u16 at 6 |
| Set incoming calls | 4 | Allowed 0/1 at 6 |
| Begin app edit | 5 | Allowed 0/1 at 6; AppIdentifier byte length u16 at 7 |
| Append app bytes | 6 | Offset u16 at 6; up to 12 bytes at 8, padded with zero |
| Save app edit | 7 | None |
| Set source switches | 8 | Allowed-source bitmask at 6 |

App edits accept 1–255 UTF-8 bytes without NUL. Appends must be contiguous and fit the declared length. An edit expires after 10 seconds or disconnect. Save accepts only a complete identifier. Calls, source switches and Save finish with Pending, then OK or Storage error after the flash write. The app requires both the matching status and BLE write response before advancing. A complete operation times out after 20 seconds.

Select freezes one record, including its allowed state, until the next Select or disconnect. It also prepares its first chunk. Subsequent Read controls slice that frozen record. The data packet contains version at 0, payload length 0–12 at 1, matching request ID u32 at 2, total record length u16 at 6, and payload at 8. The client knows the requested offset. Reject wrong IDs, lengths, out-of-order pages and invalid UTF-8.

## Status packet

| Bytes | Meaning |
|---|---|
| 0 | Version 1 |
| 1 | Last operation; 0 before the first control |
| 2–5 | Last request ID; 0 before the first control |
| 6 | Result: OK 0, Invalid 1, Busy 2, Storage error 3, Full 4, Unauthorized 5, Not found 6, Pending 7 |
| 7 | Incoming calls allowed, 0/1 |
| 8 | Catalog count, 0–4 |
| 9 | Blocked app count, 0–16 |
| 10–13 | Catalog revision u32 |
| 14–17 | Persisted policy revision u32 |
| 18 | Allowed sources: Doorbell bit 0, Sound bit 1, Fire bit 2, Smartify alarms bit 3; default 15 |
| 19 | Zero |

Catalog changes notify status without changing the last request/result. Clients refresh the catalog after current transactions finish. If catalog revision changes while collecting records, restart that read once, then schedule another refresh rather than looping indefinitely.

## Record format and limits

A record contains identifier length u16, name length u16, allowed byte 0/1, identifier bytes and display-name bytes. Maximum identifier length: 255 bytes. Maximum display name: 80 UTF-8 bytes, truncated at a character boundary. A blocked-list record has an empty name and allowed=0.

The bracelet keeps the four most recently observed app metadata records in RAM. The iPhone merges them into its persistent per-bracelet catalog. If a display name is unavailable, show the identifier until a name arrives. ArduinoBLE limits a name request to the negotiated MTU minus three bytes, with a 255-byte maximum; larger requests use the full identifier as the display fallback. Look up each name at most once while its catalog entry remains in the current ANCS session. Clear session metadata on disconnect.

Persist up to 16 blocked identifiers, the call switch and the four source switches in two checksummed flash slots. Newly observed apps are allowed by default. If a seventeenth blocked app is requested, return Full and retain the previous policy. The UI says **This bracelet can mute up to 16 apps. Enable one to mute another.** Store only user preferences, identifiers and display names; never notification text.

Bind preferences to the saved phone bond. Forgetting the bond clears its policy. Flush outside motor playback. On failed or interrupted persistence, retain the last valid policy. The app shows Saved only after confirmed persistence. Full and Storage error leave the desired change available to retry.

## Notification behavior

IncomingCall uses the independent call switch. Ordinary notifications resolve AppIdentifier before testing the app rule. A source disabled during vibration stops that phone vibration. Household priority and existing deduplication, removal and burst rules still apply. Blocked or removed records never replay when a rule changes. Smartify's own event notifications remain filtered.

Hardware checks must cover ANCS identity/name fragments, lock-screen delivery, persistence across power cycles, policy changes during vibration, catalog changes during reads, and concurrent household alerts.

## Household and alarm controls

Operation 8 accepts only the low four source bits. It persists the complete mask with the same Pending/OK confirmation rules. No new DeviceInfo capability bit is used. Household filtering runs before playback and removes muted queued sources. Detected events remain in history with skipped/interrupted outcomes. Re-enabling a source never replays old events.

Smartify's foreground alarm request also checks the saved Smartify alarms preference. Operation 7, ALARM_PREVIEW, in the existing command interface identifies alarm-owned playback; the firmware rejects it while the alarm source is muted and stops active alarm-owned playback when muted. Explicit manual previews remain available.
