# App layout and signal demo

**Goal:** Put bracelet status and recent events first, move exploration and device metadata into details, and add a separate signal simulation.

**Approved design:** Keep the smoked-black, platinum-silver and moon-white palette and the English interface. Use Home, History and Bracelet tabs. Home shows connection state and recent events. Bracelet provides connection, sync and vibration controls, plus Device details and Find signal destinations. Details contains the 3D explorer and technical information.

**Architecture:** Reuse BraceletStore and the existing Bluetooth/event code. The signal experiment owns local playback state and sample values. It does not use the transport, location services or event storage.

Welcome uses the existing bracelet artwork, silver signal rings, developer credits and an immediate **Get started** action. Completion persists after that tap. It can be replayed from **Settings → Show welcome**, returning to Settings.

## Constraints

- iOS 17+, SwiftUI, existing dependencies.
- Keep Demo mode visible and distinguish saved receiver status from a live connection.
- Show the setup limitation beside the connection state.
- Retain history, sync errors, event gaps, and the model's gesture handling.
- Preserve personal Xcode signing settings locally.
- Label the experiment "Simulated signal"; show strength and trend, without direction or measured distance.
- Respect Dynamic Type, Reduce Motion, and background playback suspension.

## Tasks

- [x] Add a UI test for signal playback, pause, signal loss, and unchanged history. Run it against the current app to confirm the destination is missing.
- [x] Reorganize Home, History and Bracelet. Move 3D and metadata into Device details. Update existing navigation tests.
- [x] Add FindSignalView with source selection, three scenarios, a signal dial, timeline and play/pause. Register the new source in Xcode.
- [x] Add the welcome screen, first-launch persistence and Settings replay.
- [x] Verify welcome replay returns to Settings and subsequent launches open Home.
- [x] Run Swift core tests and the simulator UI suite, including large text and existing model gestures.
- [x] Review screenshots at default and accessibility text sizes. Fix material issues in one batch.
- [x] Build and install the signed app on iPhone, preserve its archive, and verify the key flow.
- [x] Update usage and validation notes and review the change.

**Delivery:** Push the reviewed commit to `feat/shared-platform-demo`.

## Review focus

- Offline history stays visible without implying current receiver availability.
- Technical details remain reachable after their move.
- Signal loss clears the displayed reading.
- Pausing, leaving the page, and backgrounding stop playback updates.
- The experiment leaves real connection state and stored events unchanged.

## Execution notes

The existing development checkout is used at the user's requested branch. The only pre-existing modification is the local Xcode signing configuration; it stays out of the commit. The functional baseline has 19 core tests and 11 simulator UI tests, with three physical-iPhone demo tests completed before this layout change.

Source review confirms the navigation, signal playback and welcome implementation. The screens reuse `Theme.swift`, `Atmosphere`, `PrimaryAction`, system text styles and existing artwork. Signal playback owns local state; it has no transport or event-storage dependency. UI tests include the new flows. Default and accessibility screenshots passed visual review. The signed app is installed on iPhone 16; its original three event records are preserved. The final simulator suite passed all 16 tests. The Release build passed.
