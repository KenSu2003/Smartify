# Event and status synchronization

The native iPhone app reads a frozen snapshot after connecting and after **Sync now**. It saves complete snapshots locally and shows the last successful sync, receiver status and recent events. Browser demos keep their existing simulated flows.

The firmware stores up to 32 events in RAM. The phone retains 200 events per bracelet for the eight most recently synced bracelets. A board restart clears its RAM history and changes its boot session. Previously synced phone records remain available. The app marks a history break when a boot changes, records are missed, or sequence IDs are exhausted.

## BLE interface

The existing service is `19B20000-E8F2-537E-4F6C-D104768A1214`. DeviceInfo, Command and Result keep their existing layouts. Add these optional characteristics:

| Characteristic | UUID prefix | Properties |
|---|---|---|
| Sync Control | `19B20004` | Write with response |
| Sync Snapshot | `19B20005` | Read |
| Sync Event | `19B20006` | Read |

Append `-E8F2-537E-4F6C-D104768A1214` to each prefix. Packets are exactly 20 bytes, little-endian. A 21-byte variable write buffer detects short and oversized control packets. Older firmware with none of these characteristics still supports connection and preview. An incomplete set is a firmware error.

### Control packet

| Bytes | Field |
|---|---|
| 0 | Version: 1 |
| 1 | Operation: 1 = begin snapshot, 2 = select event |
| 2–5 | Nonzero snapshot ID |
| 6–13 | Expected bracelet boot session from DeviceInfo |
| 14–17 | Event sequence; zero for begin |
| 18–19 | Reserved: zero |

Begin copies the journal and receiver state into a separate snapshot. Select chooses one retained sequence from that snapshot. Selection uses the same snapshot ID and boot. Invalid requests clear both read values; they decode as invalid packets. Disconnect, setup exit and a new connection also clear the snapshot.

### Snapshot packet

| Bytes | Field |
|---|---|
| 0 | Version: 1 |
| 1 | Receiver: 0 unavailable, 1 recovering, 2 ready, 3 offline |
| 2–5 | Snapshot ID |
| 6–13 | Bracelet boot session |
| 14 | Event count: 0–32 |
| 15 | Flags: bit 0 older records overwritten; bit 1 sequence exhausted |
| 16–19 | Newest sequence; zero when empty |

For a nonempty snapshot, oldest sequence = newest − count + 1. Snapshot fields and event contents remain fixed while new events arrive.

### Event packet

| Bytes | Field |
|---|---|
| 0 | Version: 1 |
| 1 | Kind: 1 doorbell, 2 fire (legacy enum: smoke), 3 sound |
| 2 | Outcome: 0 received, 1 vibration started, 2 interrupted |
| 3 | Reserved: zero |
| 4–7 | Bracelet event sequence |
| 8–11 | Sensor source ID |
| 12–15 | Event age in seconds at snapshot capture |
| 16–19 | Sensor event ID |

Sequence, source ID and sensor event ID are nonzero. Outcome 1 records a motor command. The app labels it **Vibration requested**. Physical vibration is verified on the bracelet. The phone estimates event times from ages and its sync-start time; it preserves those estimates on repeated sync. The interface labels them **About … ago**. Clock synchronization is a separate feature.

### Phone exchange

1. Write begin, then wait for the BLE write acknowledgement.
2. Read and validate the snapshot, including its ID and boot session.
3. For each sequence from oldest to newest: write select, await acknowledgement, read and validate the event.
4. Validate the complete batch, merge it with local history and atomically save the file.
5. Update the displayed sync time only after storage succeeds, even when no new events arrive.

**Syncing…** marks an active request. Home, History and Bracelet display the saved sync time. **Bracelet → Sync now** starts a manual sync. VoiceOver reads the full date and time, including seconds. Firmware without event sync shows **Refresh** for device information.

Each operation has a three-second deadline; the entire sync has a twenty-second deadline. Invalid data, BLE errors or timeouts end the connection and discard the incomplete batch. The app reconnects when the user chooses; it does not resend vibration commands. Sync is automatic after connection and uses **Sync now**. Preview is disabled during sync.

After a preview Result arrives, sync can run while the bracelet finishes its five-second pattern. Snapshot reads do not restart or stop playback. Manual previews do not create household events.

## Sensor receiver integration

The [household receiver](Household-Alerts.md) validates advertisements and feeds `HouseholdAlerts`. The scheduler calls `eventJournal.record(source, sourceBoot, eventID, kind, outcome, receivedAt)` once playback ends, is interrupted or is skipped. The event age uses the original receipt time. The snapshot remains immutable during playback and ingestion.

Ready means BLE scanning started successfully. A failed start reports Recovering and retries while the motor is idle. Capability bit 0 separately records measured radio coexistence and stays clear by default. `ExtendedMillis::update` runs each loop to extend the 32-bit timer. Journal sequence IDs stop at UINT32_MAX and set the exhaustion flag.

Phone setup expires after 30 seconds without a valid preview or 60 seconds total. Sync does not extend these windows. Persistent phone-alert mode has no setup deadline. Manual previews create no household event records.

## Local storage and display

Hardware history is stored in Application Support/Smartify/bracelet-events.json. Debug simulation uses simulated-events.json. No history is sent to a server. A record is identified by bracelet source ID, bracelet boot session and event sequence. Conflicting data under an existing identity is rejected. A restart retains earlier phone records under their original boot identities.

On disconnect or app relaunch, the homepage labels the receiver report **Last known status** and displays its sync time. A connected phone shows the receiver state from its latest saved snapshot. **Device details** separately shows whether concurrent reception has passed its hardware test.

Home shows the three most recent events; the History tab shows the saved record. **Bracelet → Find signal** uses local sample playback and does not write events or send device commands.

Disk-write failures preserve the last saved history and report that the new batch could not be saved. An unreadable history file is preserved and blocks replacement; inspect or restore that file during troubleshooting. Removing the app also removes its local history.

## Hardware acceptance

| Test | Procedure | Record |
|---|---|---|
| Empty board | Open setup, connect an iPhone | Scan state, zero events, successful sync |
| Actual doorbell | Receiver records a verified event, then connect | Matching source/event IDs, one row, correct outcome |
| Repeat delivery | Deliver the same sensor tuple twice | One bracelet record and one phone row |
| New event during sync | Add an event after begin | First snapshot unchanged; next sync includes the event |
| Buffer overflow | Add 40 unique events before syncing | Newest 32 read; history-break message when records were missed |
| Phone disconnect | Disconnect during a selected-event read | No partial batch or new sync time; next connection syncs cleanly |
| Board restart | Restart after syncing, then record another event | New boot identity; saved phone history retained |
| Receiver recovery | Exit phone setup and restore sensor reception | Actual ready transition and measured recovery time |
| Radio timing | Read 32 records with normal interference | Duration, errors, retries by user and setup-window interaction |
| Motor coexistence | Start household alert while preview is active | Preview cancelled; alert arbiter controls motor; outcome matches command trace |

Run `sh scripts/test_firmware.sh`, `python3 scripts/check_event_protocol.py`, the existing protocol check and native UI tests before recording bench results. Flashing and physical measurements are performed on the team's hardware.
