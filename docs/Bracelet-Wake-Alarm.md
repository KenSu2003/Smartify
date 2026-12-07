# Bracelet wake-up alarm

The bracelet stores one one-time alarm. Set it in **Alarms → Set bracelet alarm**. Saving synchronizes the bracelet clock, writes the selected time and checks the returned schedule. **Saved on bracelet** appears after confirmation.

The alarm runs from the bracelet clock while the bracelet stays powered. Disconnecting the phone does not cancel it. Pattern version 3 turns the motor on for two seconds and leaves it off for the remaining three seconds of the alert. **Cancel bracelet alarm** removes the saved schedule.

Power loss resets the clock. The schedule remains in flash, but it will not ring until time is synchronized. Reconnect and tap **Sync bracelet time**. A schedule that has already passed is cleared. An alarm that already started is not replayed.

Choose a time within the next seven days. Times are stored in UTC. The iPhone displays them in its current time zone. A saved alarm keeps the same instant if the phone changes time zones. The bracelet uses elapsed time while powered; measure clock drift on the prototype before relying on overnight timing.

## Alert controls and priority

**Bracelet alerts → Smartify alarms** controls this vibration. Turning it off silences and consumes an alarm that becomes due; enabling it later does not replay that alarm.

Household alerts interrupt a ringing wake-up alarm. If the motor is busy when an alarm becomes due, the alarm waits for up to 30 seconds. It is then cleared without playback. The existing doorbell, acoustic and fire patterns are unchanged.

The iPhone alarms created with **+** still use AlarmKit. Their optional bracelet vibration needs an active app connection. The **Bracelet alarm** section configures the independent schedule.

## BLE interface

The optional characteristics belong to the existing Smartify service. Older firmware remains connectable and shows **Firmware update required** in the bracelet alarm section.

| Characteristic | UUID | Properties |
| --- | --- | --- |
| Alarm control | `19B2000D-E8F2-537E-4F6C-D104768A1214` | Write with response |
| Alarm status | `19B2000E-E8F2-537E-4F6C-D104768A1214` | Read, notify |

All integers are little-endian. Both packets are 20 bytes. Status is the last published snapshot. The firmware refreshes it on idle reads and state changes. Notifications and flash work wait until critical motor playback ends; a read during playback returns the preceding snapshot. The app re-reads the status after a write and confirms the matching request ID.

| Control bytes | Value |
| --- | --- |
| 0 | Version 1 |
| 1 | Operation: sync time = 1, set = 2, cancel = 3 |
| 2–5 | Nonzero request ID, increasing within a connection |
| 6–9 | Expected schedule revision; zero for time sync |
| 10–13 | UTC seconds; zero for cancel |
| 14–19 | Zero |

| Status bytes | Value |
| --- | --- |
| 0 | Version 1 |
| 1 | Result: OK = 0, invalid = 1, revision conflict = 2, busy = 3, clock invalid = 4, storage error = 5 |
| 2 | Last operation; zero before the first request |
| 3 | Flags: clock valid = 1, scheduled = 2, ringing = 4, alarm vibration allowed = 8 |
| 4–7 | Last request ID; zero before the first request |
| 8–11 | Schedule revision |
| 12–15 | Current UTC seconds; zero when clock is invalid |
| 16–19 | Scheduled UTC seconds; zero when no alarm is scheduled |

Set and cancel use the current revision. A repeated identical request does not write flash again. The iPhone requires the write acknowledgement and a matching status with the expected time and revision. A lost confirmation requires reconnecting and reading the saved schedule.

Two flash records hold revisions and checksums. A write is read back before success. The schedule is cleared in flash before playback starts, so restarting cannot replay a consumed alarm.

## Build and automated checks

Use the repository's Arduino CLI setup from [the firmware guide](../firmware/bracelet/README.md). Build both supported profiles:

```sh
firmware/bracelet/test.sh
SMARTIFY_FIRMWARE_PROFILE=nano33iot firmware/bracelet/build.sh
SMARTIFY_FIRMWARE_PROFILE=nano33iot-nina3 firmware/bracelet/build.sh
cd apps/ios/Smartify
swift test
```

The production adapter tests cover motor ownership, fire interruption and event-history results with a fake radio and motor. They do not measure the physical motor or radio.

## Hardware acceptance

Record the firmware commit, board, power source, selected time and observed result for each check.

1. Flash the matching firmware profile and connect the updated iPhone app. Save an alarm two minutes ahead. Read back the selected time.
2. Disconnect the phone and keep the bracelet on battery power. Confirm five seconds of slow pulses at the selected time. Reconnect and confirm no scheduled alarm remains.
3. Save another alarm, cancel it and disconnect. Confirm no vibration at the canceled time.
4. Save an alarm, remove bracelet power and restart. Confirm **Sync bracelet time** appears. Verify no alarm fires before clock sync. Sync before its due time and repeat; also sync after its due time and confirm it is cleared.
5. Disable **Smartify alarms**, save a short alarm and disconnect. Confirm no vibration. Re-enable the setting and confirm no replay.
6. Start a doorbell alert, then trigger fire before the doorbell pattern ends. Confirm the fire pattern takes over. Repeat with the iPhone connected and disconnected. Sync History: the doorbell is **Interrupted**, and the completed fire alert is **Completed**.
7. Let a wake-up alarm start, then trigger fire. Confirm fire takes over and the wake-up alarm does not restart.
8. Run an overnight alarm and measure timing error. Check the same sequence on battery power.

Physical acceptance is pending. No hardware was available for the November 4 software tests.
