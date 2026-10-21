# Android and Web Editions

## Android

Deliver a native Android APK using Java 17, SDK 36 and native views. Support Android 8.0 / API 26 and later.

- Keep the smoked-black, platinum-silver and moon-white palette and compact grouped actions.
- Use Home, History, Alarms and Bracelet as primary destinations. Put notification preferences in Bracelet alerts and the model in bracelet details.
- Show developer credits in Welcome for 1.5 seconds on entry, then restore the current page.
- Provide Demo mode and a separate real BLE connection with discovery, selection, device information, command results and event sync.
- Store complete event batches and keep saved history available offline.
- Let users control calls, individual apps, doorbell, sound, fire and Smartify alarm vibration.
- Schedule once or daily phone alarms. Request bracelet vibration when connected; wait up to 30 seconds for a busy connection.
- Request Bluetooth and notification access when the user chooses the corresponding feature.

The Android notification listener filters app choices locally. It sends only the category and a session UID. Titles and message bodies are neither stored nor transmitted.

## Web

Update the browser demo with the same primary navigation, a status-first Home, recent events, independent alert switches and compact controls. Preserve 3D inspection, wiring, prototype comparison and recoverable alarm edits. Deliver a standalone HTML file and the existing LAN server.

The browser edition simulates connection, history, reminders and settings. Native Android and iPhone provide the hardware connection.

## Android relay

Add optional encrypted characteristic `19B2000C-E8F2-537E-4F6C-D104768A1214` with Write with response, Read and Notify. Protocol packets are 20 bytes.

| Control field | Offset | Value |
|---|---|---|
| Version | 0 | 1 |
| Operation | 1 | 1 enable, 2 disable, 3 event, 4 removed |
| Request ID | 2–5 | Positive, increasing little-endian uint32 |
| Kind | 6 | 1 call or 2 ordinary; zero for enable/disable |
| Notification UID | 7–10 | Nonzero little-endian uint32 for event/removal |
| Reserved | 11–19 | Zero; enable/disable also zero bytes 6–10 |

| Result field | Offset | Value |
|---|---|---|
| Version, operation, request ID | 0–5 | Version 1 and echoed request |
| Status | 6 | 0 OK, 1 Invalid, 2 Busy, 3 StorageError, 4 Unauthorized, 5 Pending, 6 Unsupported |
| Session enabled | 7 | Boolean |
| Accepted count | 8–11 | Little-endian uint32 |
| Suppressed count | 12–15 | Little-endian uint32 |
| Reserved | 16–19 | Zero |

Enable and disable complete after bond-setting persistence. Android and ANCS have one active session owner. The relay uses the existing notification scheduler for call priority, duplicate filtering, burst coalescing, removal and household priority. Disconnect clears playback and session IDs; reconnect requires a new enable request. The saved phone bond and advertising policy remain in place.

See [firmware integration](../../firmware/SmartifyBracelet/README.md) and [Android validation](../Android-Validation.md) for build commands and physical acceptance checks.
