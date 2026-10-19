# Event and Status Sync Implementation Plan

> Use superpowers:executing-plans to implement each task and verify its result.

**Goal:** Sync bracelet receiver status and retained events into the existing iPhone interface.
**Architecture:** Frozen BLE snapshots, validated Swift models, atomic local history and automatic connection-time sync.
**Tech Stack:** C++11, ArduinoBLE 1.4.1, Swift, SwiftUI, CoreBluetooth, Foundation.
**Spec:** ../specs/2026-10-19-event-sync.md

## Global constraints

English UI/docs/comments; team-role wording; existing design and preview behavior preserved. iOS 17+. New packets exactly 20 bytes. RAM history 32; phone history 200 per bracelet, 8 bracelets. Operation timeout 3 seconds; sync timeout 20 seconds. No local-demo or Explorer rendering.

## Review focus

- Snapshot mutation while new events arrive: frozen event membership and ages.
- Disconnect, timeout and late replies: no partial merge or stale commit.
- Reboot and multiple bracelets: identity separation and visible history gaps.
- Storage errors: previously saved data survives; success requires a disk write.
- Older firmware: missing optional service fields does not break preview.

### Task 1: Firmware journal and GATT adapter

Files: firmware/SmartifyBracelet/EventJournal.h, SmartifyBracelet.ino, tests/event_journal.cpp, tests/adapter_timing.cpp, scripts/test_firmware.sh.
Interfaces: EventJournal::record(source, sourceBoot, eventID, kind, outcome, nowMS), setReceiver, control, snapshotBytes, eventBytes, clearSnapshot; ExtendedMillis::update.
- [x] Write C++ behavioral cases for validation, deduplication, wrap, overflow and frozen selection; run and observe missing implementation.
- [x] Implement journal and optional characteristics; keep preview unchanged. Test the production adapter's sync callbacks and disconnect reset.
- [x] Run the complete firmware suite and commit.

### Task 2: Swift protocol, sync transaction and history

Files: Sources/SmartifyCore/EventSync.swift, EventHistory.swift, Tests/SmartifyCoreTests/EventSyncTests.swift, tests/event_vectors.cpp, scripts/check_event_protocol.py.
Interfaces: SyncSnapshot, BraceletEvent, SyncTransaction actions, EventHistory merging and EventHistoryFile persistence.
- [x] Write failing tests for malformed/foreign packets, ordering, whole deadline, interruption, duplicate merge, reboot, per-device separation and storage failures.
- [x] Implement validated decoders, transaction state, bounded archive and atomic disk writes.
- [x] Generate C++ fixtures and verify them through Swift. Run all Swift tests and commit.

### Task 3: Native connection and interface

Files: App/BraceletTransport.swift, CoreBluetoothTransport.swift, MockBraceletTransport.swift, BraceletStore.swift, HomeView.swift, DevicesView.swift, EventHistoryView.swift, SmartifyUITests.swift.
Interfaces: transport sync actions/events; store syncing, saved history, receiver summary and sync result.
- [x] Add failing native UI tests for automatic sync/history, offline saved records and old firmware.
- [x] Wire optional GATT discovery and serialized reads into SyncTransaction; clear on cleanup and failure.
- [x] Add isolated simulated fixtures, durable store integration and compact English status/history views.
- [x] Generate Xcode project, run native UI tests and unsigned Release build; commit.

### Task 4: Delivery and hardware handoff

Files: docs/Event-Sync.md, docs/Hardware-Handoff.md, docs/Validation.md, README.md.
- [x] Document packets, sensor ingestion, retention, timestamp meaning and bench acceptance.
- [x] Run full relevant checks, record actual results and request independent whole-change review.
- [x] Fix significant findings with regression tests and prepare the final commit for the existing private development branch.
