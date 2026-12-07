# iPhone calls and app notifications

The bracelet receives Apple Notification Center Service (ANCS) records directly from a paired iPhone. Smartify enables the feature, shows its status and maintains the Bluetooth connection. Notification titles, sender names and message bodies are not requested or saved.

## Connect

1. Build and upload `bracelet` with the [profile for its NINA firmware](../firmware/bracelet/README.md#unified-bracelet-firmware). The `52DECF4D` bracelet uses `nano33iot-nina3`. Install the matching iPhone app.
2. Power on the bracelet. Connect from the app’s **Bracelet** tab and let sync finish.
3. Open **Home → Settings → Bracelet alerts**. Enable **Phone alerts**.
4. Accept Bluetooth pairing and notification sharing on the iPhone. The app reconnects once to request ANCS access.
5. Wait for **Phone alerts ready**. Lock the phone and run the tests below.

If sharing is unavailable, open **iPhone Settings → Bluetooth → Smartify Bracelet** and enable **Share System Notifications**. iPhone notification permissions, Focus and system delivery rules determine which notifications reach ANCS.

Demo mode includes Messages, WhatsApp and Mail, independent call controls, saved choices and reconnect synchronization. **Preview demo vibration** uses the existing simulated command flow.

## Choose notifications

Open **Home → Settings → Bracelet alerts**. **Phone alerts** enables forwarding. **Incoming calls** controls calls independently. Apps appear after the bracelet receives their ANCS metadata; newly discovered apps are enabled. Search appears when the saved list has more than eight apps.

Choices made offline show **Waiting for bracelet**. On reconnect, Smartify reads the saved policy, applies pending changes and shows **Saved** after confirmation. Failed saves keep the desired choice and offer **Retry**. Each bracelet has its own settings; Demo preferences are separate.

The bracelet can mute up to 16 apps. Enable one to free a slot. The optional [settings interface](Bracelet-Alert-Settings.md) uses three encrypted characteristics and two flash slots. The standalone vibration prototype needs this firmware before per-app controls are available.

Home alerts provides separate Doorbell, Sound alerts and Fire alerts switches. Smartify alarms controls alarm-triggered bracelet vibration. All four start enabled. Muting a household source stops its current and queued playback while keeping detections in event history. Manual vibration previews remain available.

## Vibration rules

| Input | Bracelet action |
|---|---|
| New incoming call with calls enabled | 1000 ms on / 1000 ms off, up to five seconds |
| New notification from an enabled app in another category | One 250 ms pulse in a 1.2-second window |
| Call while an ordinary notification or preview is playing | Stop that playback and start the call pattern |
| Another call during call playback | Coalesce it |
| Ordinary notification during playback or within five seconds of the last ordinary alert | Suppress it |
| Modified, Silent or PreExisting notification | Suppress it |
| Removed notification matching active playback | Stop it |
| Duplicate UID in the recent 128-entry window | Suppress it |
| Household priority, phone alerts disabled, or disconnect | Stop phone playback; do not queue a replay |

The three manual previews last five seconds. The DRV2605L uses ERM library 1, effect 118. See the [current timing table](../firmware/bracelet/README.md#patterns-and-interface). Phone alerts do not create household history records.

The session retains the most recent 128 unique notification UIDs, including ignored and removed records. New records replace the oldest entries. Duplicate suppression covers this recent-UID window; new calls continue after large backlogs. Reconnecting clears the window, and PreExisting records remain silent.

## Connection and pairing

- An unbonded bracelet advertises and accepts its first phone pairing after startup. ArduinoBLE uses the screenless Just Works pairing flow. Confirm the intended bracelet during pairing. A saved bond prevents replacement pairing until it is cleared.
- Two checksummed flash slots store one phone’s identity and link keys plus the enabled setting. Writes wait until motor playback ends. A newer valid record survives an interrupted update.
- Enabled phone mode persists across a bracelet reboot, advertises after disconnect and has no setup deadline. The iPhone retains the connection in the background only after successful opt-in. Core Bluetooth restoration and automatic reconnect support interrupted connections.
- **Disconnect** pauses the current app connection; the bracelet resumes advertising. **Phone alerts** off stops forwarding while keeping app access available. USB `exit` pauses app access until `setup` or a restart. USB `forget` clears the saved bond and pauses access; also forget Smartify Bracelet in iPhone Bluetooth settings before pairing again.
- Uploading firmware erases the FlashStorage area. Pair again after an upload.
- App connections have no setup time limit, with or without phone alerts.

## Notification source filtering

Ordinary notifications request their ANCS AppIdentifier before vibration. Notifications from `edu.duke.smartify.prototype` remain visible on iPhone and do not echo back to the bracelet. Other apps pass through their saved app rule before the vibration and coalescing rules. Calls use their ANCS category immediately.

Display names use ANCS GetAppAttributes. If a name is unavailable or its request exceeds the negotiated BLE write limit, the complete app identifier is shown. The lookup requests no title or message text. It handles fragmented responses, matches the UID and expires two seconds after receipt. Missing, malformed or timed-out identities are skipped. Control Point and Data Source must be available. Update `AncsAppFilter::appID()` if the App bundle identifier changes.

## Firmware support audit

The pinned ArduinoBLE 1.4.1 source provides encrypted characteristics, pairability control, IRK/LTK storage callbacks, connected-peer service discovery and notification subscriptions. `AncsClient.h` uses these APIs over the connection initiated by the iPhone. It rediscovers services after Service Changed and installs handlers before subscribing. The adapter uses the pinned ATT interface for nonpolling connection and encryption checks inside callbacks.

Use the pinned profile for each board: ArduinoBLE 1.4.1 for NINA 1.2.0–2.0.0, or ArduinoBLE 2.1.0 with Arduino_SpiNINA 0.0.2 for NINA 3.x. Record the chosen profile and the radio's version information before bench testing. ANCS pairing and notification delivery need physical validation on each radio profile.

## Phone-alert packets

Use suffix `-E8F2-537E-4F6C-D104768A1214`. Integers are little-endian. DeviceInfo capability bit 2 (`0x0004`) identifies this interface. Mode `4` means phone-alert mode. Bit 0 remains clear because sensor/phone concurrency has not been measured.

`19B20008` is an encrypted write-with-response control. The connected phone must authenticate against the saved or newly paired bond.

| Offset | Size | Value |
|---:|---:|---|
| 0 | 1 | Version `1` |
| 1 | 1 | Enabled: `0` or `1` |
| 2 | 18 | Zero |

The app waits for the matching enabled value in status after persistence. The GATT write response alone does not confirm that the setting was saved.

`19B20007` is a 20-byte read/notify status:

| Offset | Size | Value |
|---:|---:|---|
| 0 | 1 | Version `1` |
| 1 | 1 | State: off `0`, pairing `1`, discovering `2`, ready `3`, unavailable `4`, storage error `5` |
| 2 | 1 | Enabled: `0` or `1` |
| 3 | 1 | Authenticated encrypted connection: `0` or `1` |
| 4 | 4 | Accepted vibration count in this connection |
| 8 | 4 | Suppressed record count in this connection |
| 12 | 8 | Zero |

Status contains readiness and counts. Counts describe software decisions; measure actual motor output on the bracelet.

## Hardware acceptance

| Test | Expected result | Evidence needed |
|---|---|---|
| Household source switches | Muted source stays silent and records skipped/interrupted outcomes; enabled sources still play | Source IDs, policy mask, journal and motor trace |
| Smartify alarms switch | Disabled alarm vibration stays silent; disabling during playback stops it; manual preview still works | Operation 7 Result, source mask and motor trace |
| Call and app switches | Muted source stays silent; another enabled app still vibrates | Source ID, saved policy and motor trace |
| Mute during playback or lookup | Current source stops; pending lookup never starts muted playback | Control/status bytes and timing |
| Policy reboot and forget | Saved choices survive reboot; forgetting the bond resets them | Flash revisions, pairing and app view |
| Offline edits and reconnect | Only the matching bracelet receives pending changes | Device IDs and confirmed status |
| New app during catalog read | Complete names and rules appear after bounded refresh | Catalog revisions and chunk trace |
| Seventeenth muted app or failed write | Existing policy remains; App shows an actionable error | Result code and retry behavior |
| Initial pairing | Pairing and notification-sharing prompts; Ready after subscription | iPhone/iOS, NINA version, status bytes |
| Incoming call, answered call, missed call | Medium call pattern; removal stops active playback; new missed-call notification follows ordinary rules | Motor trace with notification times |
| Messages and two other apps | One ordinary pattern per accepted notification; rapid bursts coalesced | App/category, timing, accepted/suppressed counts |
| Existing notifications after reconnect | No vibration from PreExisting records | Reconnect log and motor trace |
| Locked phone and app background | Notification reception while paired and connected | Lock/background timestamps and output |
| Sharing denied, revoked, restored | Unavailable status, then recovery after sharing is restored | Bluetooth sharing setting and status |
| Bluetooth off, range loss, reboot | Motor stops after disconnect detection; reconnect resumes without replay | Supervision timeout and reconnect timing |
| Phone alerts off and USB forget | Playback stops; setting/bond behavior survives reboot | Status, restart, pairing prompts |
| Invalid controls and another phone | Rejected control; saved phone remains the owner | ATT result, status and motor trace |
| Household alert overlaps call | Household motor ownership wins; no delayed phone replay | Receiver integration and both signal traces |
| Receiver plus phone radio load | Household reception, ANCS delivery and motor timing meet measured requirements | Two sensor nodes, phone, latency/loss measurements |

The household receiver controls motor ownership and records event outcomes. Run the [household matrix](Household-Alerts.md#hardware-acceptance) alongside these checks. Keep concurrent-alert capability bit 0 clear until those tests pass. Verify the AppIdentifier filter with a fresh Smartify event notification and a message from another app.

## Sources

- [Apple ANCS specification](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html)
- [ANCS categories and flags](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Appendix/Appendix.html)
- [Core Bluetooth ANCS option](https://developer.apple.com/documentation/corebluetooth/cbconnectperipheraloptionrequiresancs)
- [ArduinoBLE version compatibility](https://github.com/arduino-libraries/ArduinoBLE)
- [FlashStorage](https://github.com/cmaglie/FlashStorage)
