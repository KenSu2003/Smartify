# Verification and open work

Keep three kinds of evidence separate.

| Kind | What it means here |
|---|---|
| Software test | A host, simulator, or compile check in the repository. It passed or failed on a computer |
| Bench measurement | A number taken from a physical board, motor, or radio. Write it in the bench notes with the commit and the board id |
| Planned | Named in the firmware or the docs, and not implemented in commit `3d87afb` or `ecfcbde` |

The shared-platform validation write-up is `docs/Validation.md`. Android's scope is `docs/Android-Validation.md`. The browser's scope is `docs/Shared-Demo-Validation.md`. The phone-link matrix in `docs/Bench-Guide.md` still marks the physical rows as pending bench work. Do not read a passing host test as a passing motor or radio test.

## Software checks that the tree is set up to run

From the repository root:

| Command | What it exercises |
|---|---|
| `sh bracelet/test.sh` | Sanitized C++ tests for the bracelet: phone alerts, the Android relay, the wake alarm, and the production adapters |
| `sh libraries/SmartifySensors/test.sh` | Household packet rules shared by the doorbell and the bracelet |
| `python3 apps/ios/check_protocol.py` | C++ phone packets checked by the Swift codec |
| `python3 apps/ios/check_event_protocol.py` | Event-sync packets |
| `sh bracelet/build.sh` | Unified bracelet sketch against the pinned core and libraries |
| `sh doorbell/build.sh` | Doorbell sketch |
| `swift test` in `apps/ios/Smartify` | SmartifyCore byte vectors and transactions |
| `xcodebuild ... build-for-testing` | Debug simulator build of the iPhone app |
| `./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug` | Android unit tests, lint, and a debug APK |
| `python3 -m unittest discover -s web/tests` and `node --test web/tests/*.test.cjs` | Browser session logic. They do not open Safari or Chrome |

Progress notes in `docs/Progress.md` record two earlier bracelet builds: 67,060 bytes of flash and 9,716 bytes of global RAM at the 19 October milestone, and 77,836 bytes of flash and 11,672 bytes of global RAM for the later phone-alert Nano build. Those figures belong to those milestones. Rebuild and read the current size from Arduino CLI if you need the size of commit `3d87afb`.

Acoustic tuning notes that are in the sketch comments, from the SFM-27 bench: peak near 3500 Hz, scores often 200–300, quiet frames near amplitude 11 rejected by the floor of 40. Those comments are the tuning record. Repeat the measurement if the microphone, the buzzer, or the ADC prescaler changes.

## Physical work the docs still leave open

The snapshot lists these as hardware checks, not as finished measurements:

- Assemble the nodes and confirm every rail and common ground.
- Measure the three motor rhythms: period, five-second length, intensity, I2C and radio latency, and that disconnect stops a phone preview.
- Confirm DRV2605L drive voltage against the installed motor.
- Run the household matrix: loss under rapid doorbell presses, fire and sound episodes, priority, duplicates, reboot, and a disconnected motor driver.
- Measure phone and household coexistence before setting `SMARTIFY_CONCURRENT_RADIO_VERIFIED`.
- Pair iPhone ANCS and the Android relay on hardware, including a locked phone and a second phone rejected while a bond is stored.
- Measure bracelet-alarm drift, cancellation, and behavior after battery removal. One alarm is implemented. Overnight timing is not yet a recorded measurement.
- Fill `docs/bench/power-measurements.csv` at the battery input.

The sensor-module branch does not include an automated test target. Its check is the serial log: sample rate, score, object temperature, winning purpose, and the advertised name.

The heat-alarm branch does not include an automated test target. Its check is the serial temperature line and a buzzer that stays on for the whole alarm.

## Planned behavior, not in these commits

- A physical setup button and GPIO on the bracelet. Serial `setup` and `exit` are the stand-in.
- Phone-side editing of the sensor-module `kEvents[]` table.
- Authenticated household packets, a production company id, and source enrollment. The current payload uses company id `FFFF` and accepts nearby Smartify broadcasts.
- Repeating alarms stored on the bracelet. One one-time bracelet alarm is implemented.
- Concurrent-radio capability bit. The code path exists and stays off until the bench matrix is recorded.
- The browser edition connecting to a real bracelet.

## Design choices that explain the code

- Radio starts before the fast-ADC register writes on the sensor module. The NINA module needs a quiet startup.
- WiFiNINA is excluded from the BLE sketches so the radio is not left in Wi-Fi mode.
- The heat-alarm buzzer is continuous. A 200 ms beep was tried and removed because the tone detector lost the pitch.
- The bracelet motor uses the prototype's ERM, library 1, and effect 14 settings. Drive voltage is a measurement, not a constant in the sketch.
- New vibration requests during playback return busy. The firmware does not queue an unbounded list of previews.
- Disconnect stops phone playback. A household rhythm already running continues.
- Notification text is not stored on the bracelet and is not sent by the Android relay.
- The browser demo is a separate simulation. Passing it does not qualify the firmware.
