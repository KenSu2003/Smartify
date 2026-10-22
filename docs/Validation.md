# Automatic app access — October 22, 2026

The bracelet advertises after startup and disconnect. App connections stay available without a setup deadline, including when Phone alerts is off. USB `exit` pauses app access until `setup` or a restart.

| Check | Result |
|---|---|
| Firmware host tests | Passed with AddressSanitizer and UndefinedBehaviorSanitizer |
| SPI build | 103,584 bytes flash; 21,060 bytes global RAM |
| UART build | 102,300 bytes flash; 21,060 bytes global RAM; linker section-alignment warnings |
| Bracelet upload | Flash verification passed on device `52DECF4D` |
| Startup diagnostics | Phone available, receiver scanning and motor ready |
| Mac radio scan | Received connectable Smartify Bracelet advertisements with service `19B20000-E8F2-537E-4F6C-D104768A1214` |
| iPhone connection | User confirmed connection and Device ID `52DECF4D` on the installed firmware |
| Doorbell reception while connected | User confirmed 3 of 3 vibrations and 3 new Doorbell records after sync |
| Battery-powered reconnect | User confirmed scanning and reconnecting to device `52DECF4D` |
| Repeat sync | User confirmed no duplicate history records after reconnect |

Physical testing found two radio constraints: advertising configuration failed during active scanning, and continuous scanning prevented the Mac from receiving the bracelet's advertisements. The firmware configures advertising before scanning and receives for 20 ms every 100 ms. Reopening app access briefly pauses the scan before configuring advertising, then resumes reception.

Regression coverage includes automatic discovery, idle connections beyond two minutes, doorbell playback and event sync during a connection, disconnect stopping, reconnect, existing bonds, advertising retry, scan-configuration recovery, timer rollover and USB pause/resume.

## Earlier doorbell-to-bracelet verification — October 22, 2026

The unified firmware is installed on bracelet `52DECF4D`. It receives the doorbell prototype's broadcasts and plays the medium five-second vibration pattern. The user confirmed all three presses under USB power and all three after switching back to battery power, with the devices about one metre apart and presses at least six seconds apart.

| Check | Result |
|---|---|
| Radio profile | `nano33iot-nina3`: ArduinoBLE 2.1.0 and Arduino_SpiNINA 0.0.2 |
| Firmware host tests | Passed with AddressSanitizer and UndefinedBehaviorSanitizer |
| Nano 33 IoT build | 103,328 bytes flash; 21,052 bytes global RAM |
| Firmware upload | Flash verification passed |
| Startup status | Receiver scanning; radio, motor and device identity ready |
| USB-powered bracelet | User confirmed 3 of 3 doorbell-triggered vibrations |
| Battery-powered bracelet | User confirmed 3 of 3 doorbell-triggered vibrations |

The old UART radio profile received no HCI response on this bracelet. The SPI profile restored scanning. Both profiles remain available for the team's boards. A logging fix also keeps repeated startup failures from hiding the original diagnostic message; its regression test covers queue overflow and deferred output during vibration.

The connection, Doorbell sync and duplicate checks are recorded above under Automatic app access.

## Earlier bracelet alert controls and entry Welcome — October 21, 2026

Bracelet alerts provides independent controls for calls, discovered apps, doorbell, sound, fire and Smartify alarm vibration. Offline choices apply after reconnect and show Saved after firmware confirmation. Welcome appears on each app entry and preserves the current page. Scan, Connect, Continue and playback use compact text/icon actions and native rows.

| Check | Result |
|---|---|
| Swift core | 51 tests passed: 38 XCTest and 13 Swift Testing tests |
| Shared packets | C++ settings, command and event fixtures match Swift decoding |
| Simulator UI | All 35 cases passed across the full run and targeted reruns |
| Firmware host tests | 17 executables passed with AddressSanitizer and UndefinedBehaviorSanitizer; startup also passed across timer rollover |
| Nano 33 IoT build | 98,572 bytes flash; 20,084 bytes global RAM; 12,684 bytes RAM remaining |
| iPhone Release build | Passed with signing disabled |
| Signed iPhone app | Built and installed on iPhone 16 |
| Physical iPhone, Demo mode | Per-app choices, offline edits, reconnect, Welcome, all source switches, muted alarm behavior and alarm save/edit/restart/delete passed |
| Visual review | Standard and maximum Dynamic Type settings, Welcome and playback captures inspected |
| Code review | Transaction ordering, persistence, source cancellation, Welcome state and alarm replacement reviewed |

An interrupted alarm edit on the iPhone exposed an AlarmKit replacement error. The app now cancels the existing ID before scheduling its replacement and retains the original record until the edit is saved. Saving an unchanged alarm leaves its scheduled instance in place. The interrupted edit recovered and the four original alarm records were preserved.

UI reruns corrected test taps on partially obscured switches and scrolling to off-screen alarm results. A mock refresh now reloads settings after a failed edit. Regression coverage includes per-bracelet isolation, delayed acknowledgements, persistence errors, queued edits, catalog refresh bounds, source masks and alarm/manual-preview independence.

The battery-powered prototype's connection and motor output were verified earlier in this session. Physical all-source filtering, paired-phone persistence, locked-phone notifications and sensor/phone radio coexistence require the unified firmware and the [hardware acceptance checks](Phone-Alerts.md#hardware-acceptance).

## Earlier battery-powered prototype connection — October 21, 2026

The iPhone app now recognizes the standalone bracelet's single vibration-code characteristic. It connects in **Prototype bracelet** mode, sends a medium five-second vibration and sends stop before disconnecting. Unsupported profiles show update instructions. The existing visual design and English interface remain.

| Check | Result |
|---|---|
| Swift core | 29 tests passed |
| Full simulator UI | 25 tests passed, including prototype vibration, update instructions, event history, alarms, notifications and Welcome |
| iPhone Release build | Passed with signing disabled |
| Signed iPhone app | Built and installed on iPhone 16 |
| Physical Bluetooth test | Connected to the battery-powered bracelet ending 1F18; vibration write acknowledged; disconnect completed |
| Motor observation | User confirmed the requested five-second vibration after the separate startup buzz |
| Firmware host tests | 13 executables passed with AddressSanitizer and UndefinedBehaviorSanitizer; startup also passed across timer rollover |
| Unified Nano firmware build | 82,956 bytes flash; 13,172 bytes global RAM |
| Visual check | Physical iPhone connection and vibration-result captures inspected |

The first physical scan found no bracelet. After the user restarted the bracelet, the complete connection, vibration-request, history-status and disconnect test passed. The installed bracelet firmware stayed unchanged and the bracelet remained on battery power.

Prototype tests cover all three command bytes, invalid readable states, acknowledgement timeout, late replies and disconnect during an outstanding write. Stop waits for the preview write acknowledgement before sending its own write. Repeated disconnect requests preserve that stop sequence.

The unified firmware now retries BLE and motor initialization. Host tests cover failed startup, motor recovery, retained phone sessions and timer rollover. Physical startup recovery remains to be tested on that firmware. Device information, event synchronization, household alerts and ANCS require the unified firmware and the [hardware acceptance checks](Household-Alerts.md#hardware-acceptance).

## Earlier household integration — October 21, 2026

Doorbell, fire and sound broadcasts now reach the unified bracelet scheduler and event journal. The App keeps its design, displays the receiver state and labels fire events consistently.

| Check | Result |
|---|---|
| Firmware host tests | 12 executables passed with AddressSanitizer and UndefinedBehaviorSanitizer |
| Shared phone/event packets | C++ output matches the existing Swift fixtures |
| Swift core | 26 tests passed |
| Full simulator UI | 23 tests passed, zero failures |
| iPhone Release build | Passed with signing disabled |
| Bracelet Nano build | 82,444 bytes flash; 13,160 bytes global RAM |
| Doorbell Nano build | 58,364 bytes flash; 5,676 bytes global RAM |
| Acoustic Nano build | 70,216 bytes flash; 7,720 bytes global RAM |
| Visual check | Device details and synced history captures inspected |

The SAMD linker reports section-alignment warnings; all three builds complete. Arduino profiles include the repository's shared sensor library.

Review regressions verify that household alerts preserve ordinary setup connections, queued events retain their receipt time and expired events skip playback. ANCS AppIdentifier lookup filters Smartify notification echoes while forwarding another app's notification. Tests cover fragmented and mismatched attribute responses, timeout, opt-out during a request, and a call arriving inside an ATT write.

Physical setup, soldering, classifier accuracy, wireless loss and latency, phone sharing, motor output and power measurements remain in the [household acceptance matrix](Household-Alerts.md#hardware-acceptance). Rapid presses replace the previous broadcast; measure losses. Source enrollment/authentication remains separate work. Deduplication retains 16 source/boot pairs and the journal retains 32 outcomes.

## Earlier ANCS phone alerts — October 21, 2026

The firmware receives shared iPhone notifications through ANCS. The app enables the feature, displays readiness and retains the paired connection in the background. The existing manual vibration patterns, event history and visual design remain.

| Check | Result |
|---|---|
| Firmware host suites | Passed with AddressSanitizer and UndefinedBehaviorSanitizer: phone link, adapter timing, event journal, notification rules, phone mode, bond storage and ANCS adapter |
| Shared wire fixtures | C++ phone-link and event output matches the Swift fixtures |
| Swift core | 26 tests passed, including phone status/control decoding and mode compatibility |
| Nano 33 IoT build | Passed: 77,836 bytes flash, 11,672 bytes global RAM |
| iPhone Release build | Passed with signing disabled |
| Full simulator UI | 23 tests passed, including enable/disable, background retention, legacy firmware, notifications, alarms, history, Explorer gestures and Welcome |
| Visual inspection | Standard and maximum Dynamic Type captures checked; controls remain readable and reachable |

Review regressions cover a backlog beyond 128 UIDs, nested BLE callbacks, stale sources after Service Changed, notification arrival during subscription, save failure, motor-init failure and malformed records. The adapter uses nonpolling ATT queries inside callbacks. It defers motor output until blocking discovery returns.

The first switch test tapped the row center. Targeting the switch control completed enable, background and disable checks. The native switch implementation was unchanged for this correction.

Physical ANCS pairing, NINA encryption, notification permissions, locked-phone delivery, radio coexistence and motor output require the [hardware matrix](Phone-Alerts.md#hardware-acceptance). The household integration below adds sensor reception; physical coexistence remains part of the bench matrix.

## iPhone alarms and notifications — October 20, 2026

Alarms supports one-time, daily and weekday schedules through AlarmKit on iOS 26+. A ringing alarm requests one vibration when Smartify is in the foreground and its bracelet is ready. Notification settings control alerts for newly saved events and provide a test notification and bracelet vibration preview.

| Check | Result |
|---|---|
| Swift core | 24 tests passed, including alarm dates, edit journal state, vibration transitions and event notification filtering |
| Simulator UI | 20 cases passed in the full 21-case run; the remaining large-text test passed after correcting its tap target |
| Physical iPhone 16, Demo mode | Three tests passed: alarm save/disable/restart/delete, notification permission and vibration preview, timed alarm/vibration/stop |
| Notification navigation | Tapping the test notification closed Settings and opened History |
| iPhone Release build | Passed with signing disabled |
| Signed Debug app | Built, installed over the existing app and launched on iPhone 16 |
| Saved data | The original three event records were unchanged; test alarms were removed |
| Visual review | Independent review approved the standard iPhone and maximum Dynamic Type captures for Alarms and Notifications |

The large-text test initially tapped Done because the switch row was partly behind the navigation bar. It now scrolls the full row into view before tapping. The app code was unchanged for this correction.

Code review led to an atomic alarm edit journal, cancellation checks during notification delivery, test timing calculated after authorization and main-actor notification navigation.

Calls and other apps' notifications require paired ANCS firmware and a continuous phone connection. The current page provides a vibration preview. Physical motor output, locked-phone forwarding and sensor/phone radio concurrency remain in the [hardware acceptance plan](Alarms-Notifications.md#hardware-acceptance).

## App navigation and signal demo — October 20, 2026

Home shows connection status and recent events. History has its own tab. Bracelet holds connection, sync and vibration controls; Device details contains the 3D explorer and technical fields. Welcome shows the bracelet artwork, developer credits and Get started, with replay in Settings.

Find signal plays local sample values for Doorbell, Sound alert and Fire alarm. Its three scenarios cover increasing strength, decreasing strength and signal loss. The page displays Simulated signal and supports pause, resume and timeline scrubbing.

| Check | Result |
|---|---|
| Swift core | 19 tests passed |
| Full iPhone simulator UI suite | 16 tests passed, 0 failures |
| Physical iPhone 16, Demo mode | Connection/vibration/reconnect, source selection with unchanged history, playback/signal loss and Welcome replay passed |
| iPhone Release build | Passed with signing disabled |
| Signed Debug app | Signature verified, installed and launched on iPhone 16 |
| Saved history | Installation preserved the archive byte for byte; all three original events remain after testing and the sync time advanced |
| Visual review | Default and maximum Dynamic Type captures reviewed; Home word wrapping corrected; Welcome credits and signal controls remain reachable |
| Code review | Navigation path, history-state messages and connection waits corrected and reviewed |

The navigation regression checks that Home returns to bracelet controls after visiting either detail screen. History shows active sync and firmware-update instructions. Existing Explorer drag, zoom and photo comparison tests remain in the simulator suite.

Signal playback uses local state. BLE commands and stored events stay unchanged during the experiment. Physical bracelet radio, receiver and motor validation follows the [bench matrix](Bench-Guide.md).

## Unified bracelet interface — October 20, 2026

The unified firmware retains the prototype's slow, medium and fast rhythms for five seconds. It exposes DeviceInfo, correlated command Results and event snapshots through six characteristics. Pattern version 2 identifies the three rhythms; the app also reads version 1.

| Check | Result |
|---|---|
| Firmware host tests | Six phone-link groups, production adapter and event-journal suites passed with AddressSanitizer/UndefinedBehaviorSanitizer |
| Cross-language packets | Generated command, Result and event packets match the Swift fixtures |
| Swift core | 19 tests passed, including both firmware pattern versions |
| iPhone simulator UI | 11 tests passed: connection, vibration, sync/history, errors, lifecycle and Explorer gestures |
| Physical iPhone 16, Demo mode | Three tests passed: connection/vibration/reconnect, automatic sync/offline history, manual refresh/persistence |
| Nano 33 IoT build | Passed: 67,156 bytes flash, 9,732 bytes global RAM |
| iPhone Release build | Passed with signing disabled |
| Independent code review | No actionable findings |

The production-adapter test checks every scheduled GO/STOP transition for all three patterns with a stalled USB diagnostic sink. It also checks empty sync, retained events, sync during playback, late-cycle skipping and disconnect stopping. Manual previews leave household history unchanged.

The signed Debug app was installed over the existing iPhone app. Installation preserved the saved archive byte for byte. After the three tests, all three original event records were unchanged and the saved sync time had advanced. The device screen showed protocol 1 and pattern version 2.

The new bracelet-and-home icon was built, installed and launched on iPhone 16. The saved archive was unchanged. Its 1024 × 1024 source is opaque, and the iPhone simulator Home Screen shows the complete artwork within the system mask. Running the asset script regenerated the Home hero and preserved the icon byte for byte.

Build and upload the [unified sketch](../firmware/SmartifyBracelet/README.md), then run the [hardware matrix](Bench-Guide.md). Physical waveform, drive voltage, BLE timing and sensor reception remain to be verified on the bracelet.

## Earlier iPhone Explorer gestures — October 19, 2026

Model drags and pinches stay within the Explorer's model interaction, including when a finger crosses the canvas edge. Gestures starting outside the canvas scroll the page. **Done** closes the Explorer. The design and English interface are unchanged.

The original long downward drag dismissed the sheet. Disabling dismissal alone left a visible sheet rebound. The fix cancels native touch handling for sequences starting on an interactive canvas and disables sheet dismissal. The model's pointer handlers continue to handle rotation, zoom and selection.

| Check | Result |
|---|---|
| Swift core | 17 tests passed |
| Full simulator UI suite | 11 tests passed |
| Physical iPhone 16 | Both Explorer gesture tests passed |
| iPhone Release build | Passed |
| Signed Debug app | Built, signature verified, installed and launched on iPhone 16 |
| Saved history | Archive unchanged after installation |

## Gesture verification

- Automated UI checks: long downward drag beyond the canvas, upward drag, changed model image, stable page position, outside-origin scrolling, component focus, blank-space reset, pinch zoom, photo/model round-trip and Done.
- Simulator and iPhone recordings: the header and tabs stay fixed throughout the model drag while the model rotates. This checks the movement between touch-down and release, in addition to the UI test's final positions.
- Reproduction: open **Home → Explore in 3D → Inside**. Drag from the upper half of the model to below its lower edge, then drag upward. Pinch the model, tap **Controller**, tap empty space, switch to **Prototype Photo** and back, then scroll from below the model.

To retain the UI test recording, set `SystemAttachmentLifetime` to `keepAlways` for `SmartifyUITests` in the generated `.xctestrun` file before running `test-without-building`. Inspect the screen recording in the `.xcresult` attachments. Watch the header during the drag, including when the finger leaves the canvas.

## Earlier iPhone wording and sync-time validation — October 19, 2026

Home, Devices, History, Settings and Alarm use shorter English labels. The existing colors, layout and bracelet artwork remain. Devices shows sync progress and the last saved sync time. Home and Devices share the same timestamp view; VoiceOver receives the full date and time, including seconds.

| Check | Result |
|---|---|
| Swift core | 17 tests passed |
| Full simulator UI suite | 9 tests passed |
| Physical iPhone 16, Demo mode | Connection/vibration flow and manual-sync/persistence flow passed |
| Signed Debug app | Built, installed over the existing app and launched |
| History preservation | Installation preserved the archive; subsequent sync retained all 3 original events |
| Manual sync | Saved time advanced; relaunch retained the new time |
| Rejected sync data | Last successful timestamp and saved events retained |
| Native screenshots | Standard and large text inspected; device footer confirmed on iPhone 16 |

The previous build also advanced its saved timestamp in a controlled simulator refresh. The earlier report of an unchanged physical-phone timestamp was not reproduced, so its original cause remains undetermined. On the updated physical iPhone, the saved time advanced from 16:04:37 UTC to 16:24:08 UTC while all three event records stayed unchanged. The UI test separately compared the timestamps before and after manual sync, then checked the value after relaunch. Sync and storage algorithms are unchanged.

These physical-phone tests use the virtual bracelet. Real BLE synchronization, sensor reception and motor output still require the bracelet and the [hardware acceptance checks](Event-Sync.md#hardware-acceptance).

## Earlier event sync validation — October 19, 2026

| Check | Result |
|---|---|
| Firmware host tests | Six phone-link groups, production adapter timing/sync checks and event-journal suite passed with AddressSanitizer/UndefinedBehaviorSanitizer |
| Cross-language packets | Original phone packets and new event snapshots generated by C++ match the Swift fixtures |
| Swift core | 17 tests passed: 8 existing cases and 9 event sync/history cases |
| Native iPhone UI | 8 simulator UI tests passed |
| iPhone Release build | Unsigned iPhone SDK build passed |
| Nano 33 IoT build | Passed: 67,060 bytes flash, 9,716 bytes global RAM |
| Existing browser demo | 25 Node tests and 6 Python tests passed |

Event tests cover frozen snapshot selection, wrong IDs/boots/lengths, duplicate sensor delivery, ring overflow, millis wrap, ordered acknowledgements, operation and whole-sync deadlines, history retention, multi-device isolation, reboot gaps, conflicting saved identities, atomic storage round-trip and storage errors.

Independent review found that merge-validation errors shared the disk-error path. They now disconnect and display the protocol error; disk failures retain the archive and permit Refresh. The native regression reproduces conflicting same-ID events and checks both disconnection and preserved history. The README now describes all six characteristics.

Native simulator screenshots cover saved offline records and the event-history sheet. The Explorer and browser demo were not rendered in this increment. Real-radio packet timing, installation/signing, physical motor output, sensor ingestion and recovery remain the [hardware acceptance work](Event-Sync.md#hardware-acceptance). Event timestamps are approximate; RAM events not synced before power loss are lost.

## Earlier phone-link validation — October 18, 2026


Software builds and automated tests passed. Physical installation, radio behavior and motor measurements are the next integration step.

## Results

| Check | Result |
|---|---|
| C++ tests with AddressSanitizer and UndefinedBehaviorSanitizer | 6 core groups and 1 production-adapter timing regression passed |
| C++ packet vectors checked by Swift | DeviceInfo, command, accepted, duplicate, busy and disconnect packets match |
| Swift package | 8 tests passed |
| Nano 33 IoT build with pinned dependencies | Passed; 65,212 bytes flash and 7,920 bytes global RAM |
| iPhone Release SDK build with signing disabled | Passed |
| Native simulator UI tests | 5 tests passed |
| Code review | USB logging timing issue fixed; see [review](Review.md) |

The adapter regression runs the production sketch with a stalled USB sink. GO/STOP calls occur at 0/150/300/450 ms, and disconnect stops the preview before logging.

Core tests cover scheduler boundaries, late ticks, millis rollover, setup deadlines, repeated setup entry, invalid packets, zero IDs, duplicates, cache eviction, old IDs, BUSY results, disconnect, alert preemption and unavailable motor hardware. The protocol check generates packets with the C++ controller and reads them with the Swift implementation. Native UI tests use the Debug simulated transport.

Toolchain: Xcode 27.1 (27A9275), Swift 6.4, iPhoneOS SDK 27.1, iOS 27.0 simulator, Arduino SAMD 1.8.14, ArduinoBLE 1.4.1, Adafruit DRV2605 1.2.4 and BusIO 1.17.4. Build output goes to `/tmp` because Desktop file-provider metadata interfered with ad-hoc signing.

## Next checks and implementation work

- Install a signed app on an iPhone and flash the matching bracelet firmware. Run the [bench matrix](Bench-Guide.md).
- Measure the motor waveform, intensity, I2C failures and disconnect-to-stop latency. An OK Result confirms command acceptance; the physical measurement confirms output.
- Replace serial setup with the agreed button and GPIO.
- Add the household sensor receiver and measure recovery and radio concurrency. Current firmware ends setup in Recovering mode with advertising off and capability bit 0 clear.
- Test the explorer in WKWebView and complete VoiceOver checks. Explorer validation so far covers source files and packaged assets.
- Define device enrollment and pairing for use beyond the team bench.

Commands are in the root and iPhone READMEs. Build logs and xcresult files are stored locally in `/tmp`.
