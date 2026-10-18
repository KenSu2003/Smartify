# SDD ledger — plan: docs/superpowers/plans/2026-10-18-smartify-phone-link.md

Pre-flight: Task 1 packet bytes consumed by Task 2 Swift and Arduino adapters: use one canonical fixture and existing 20-byte contract. Task 2 source + pinned dependencies consumed by Task 3 clean-build validation.

Ruling: use an isolated staging directory until Git authentication is available; the course folder is not a repository. This avoids creating unrelated course history. A real clone will be used before push; until then no GitHub completion is claimed.
Ruling: the absent physical setup button and absent sensor receiver prohibit inventing GPIO or claiming recovery. Use explicit serial setup for this bench build; leave sensor recovery pending F0. Cost: a USB terminal is needed for initial bench setup and this firmware cannot replace household-alert firmware yet.
Ruling: retain existing effect14 configuration with finite trigger windows; do not invent motor voltage or RTP drive levels. Cost: the measured tactile waveform remains a Raul bench acceptance item.

Task 1: in progress.

Task 1: complete. RED: executable failed at enterSetup as expected; GREEN: six firmware behavior groups pass with ASan/UBSan.
Task 2: in progress. ARM compile passed using SAMD 1.8.14, ArduinoBLE 1.4.1, DRV2605 1.2.4, BusIO 1.17.4 (65,100 flash / 6,756 RAM bytes).
GitHub Desktop existing account was refreshed successfully through the official browser callback. Clone obtained at implementations/Smartify, branch feat/iphone-bracelet-link based on main 825fb71. The staging directory is now superseded; all further changes go into the real checkout.

Task 2: complete for the software scope. Pinned sketch-profile compile passes (65,068 flash / 6,756 RAM), C++ sanitizer tests pass, actual C++/Swift compatibility plus 8 Swift tests pass, 5 native UI tests pass, unsigned iPhone Release build succeeds. Physical installation, motor measurement, and sensor recovery are pending hardware; none is claimed as tested.
Driver-unavailable behavior: RED at enterSetup, then GREEN with DeviceInfo readable and preview UNSUPPORTED/capability absent.
Task 3: in progress. Final read-only review is next; authenticated GitHub Desktop will publish only this development branch after review.

Final: fixed blocking USB diagnostics — production-adapter regression RED at 8640ms, GREEN with exact 0/150/300/450ms GO/STOP calls under a stalled sink and no USB access while active. Core groups plus adapter regression pass with ASan/UBSan.
Final: corrected the historical acceptance table's sensor-recovery wording to match the bench scope. No functional sensor-recovery claim added.
Final: Ruling: physical/electrical/radio/I2C/disconnect/sensor evidence remains unverified; the offline explorer remains unautomated by the standing restriction; reviewed static compatibility and existing build/UI results are reported with those limits. Cost: on-device acceptance is still required before calling the system integrated.

Task 3: code/review complete. Final pinned Arduino build: 65,212 flash / 7,920 global RAM; six core groups and actual-adapter stalled-USB regression pass; C++/Swift compatibility and all eight Swift tests pass. Native source is unchanged since the green five-test UI and Release build. Development branch is ready for the already-authorized GitHub Desktop publication; main remains untouched.
