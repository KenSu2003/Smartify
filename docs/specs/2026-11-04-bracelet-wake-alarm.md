# Bracelet wake-up alarm

Implement SMARTIFY-147 and automate the integration checks for SMARTIFY-144.

- Store one one-time UTC alarm on the bracelet. The iPhone sets its clock, saves a time, reads the saved state, and cancels it.
- Keep the current English Alarms screen and add a compact Bracelet alarm section. Existing iPhone alarms continue unchanged.
- Use two flash records with a revision and checksum. Report success after readback verifies the write.
- Keep the clock in elapsed time while powered. Disconnect preserves it. Restart invalidates it; the app shows “Sync bracelet time.” An expired stored alarm is cleared when time is synchronized.
- Play the existing slow pattern for five seconds. Respect the Smartify alarms switch. Household alerts take priority. Wait up to 30 seconds for a busy motor, then consume the alarm without playback.
- Consume an alarm in flash before vibration so a restart cannot replay it.
- Add optional BLE control/status characteristics at 000D/000E in the existing service. Keep device-info capabilities unchanged for existing clients.
- Commands and status are 20 bytes, little endian. Commands: version, operation, request ID, expected revision, UTC seconds, six reserved zero bytes. Operations: sync=1, set=2, cancel=3. Status: version, result, operation, flags, request ID, revision, current UTC, alarm UTC. Flags: clock valid=1, scheduled=2, ringing=4, allowed=8.
- Reject malformed packets, reused IDs with different content, stale revisions, past dates and writes during other vibration. A rejected write leaves the saved alarm unchanged.

Use the existing nonblocking loop and flash library. A phone-triggered timer cannot meet the disconnected requirement; additional RTC hardware is outside this sprint.

Physical acceptance covers battery operation, cancellation, restart, clock drift, and fire-over-doorbell playback with the phone connected and disconnected. Hardware is unavailable on November 4; record automated results separately.

Status snapshots refresh on idle reads and state changes. Radio notifications wait until motor playback ends. The firmware publishes no periodic clock notifications. Failed automatic flash writes retry at one-second intervals.
