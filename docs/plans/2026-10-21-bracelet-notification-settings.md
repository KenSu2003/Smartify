# Bracelet Notification Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Add independent call, app, household and alarm vibration controls; show Welcome on each app entry and refine action styling.

**Architecture:** Extend the existing ANCS filter and paired Bluetooth transport with an optional settings interface. Keep desired iPhone preferences separate from firmware-confirmed state. Welcome uses scene entry state and preserves the current navigation.

**Tech Stack:** SwiftUI, Core Bluetooth, SmartifyCore, ArduinoBLE 1.4.1, FlashStorage and the existing C++ host fakes.

**Spec:** `docs/specs/2026-10-21-bracelet-notification-settings.md`; packet contract: `docs/Bracelet-Alert-Settings.md`.

## Global constraints

- Keep English product text and current colors/layout conventions.
- Work on the existing `feat/shared-platform-demo` branch; preserve the user's local Xcode signing diff.
- Keep the battery-powered bracelet on its current firmware. Build the new firmware and document physical checks.
- Old DeviceInfo and phone-alert packet formats stay unchanged; the new interface is optional.
- Follow the exact operations, packet sizes, status codes and bounds in the packet contract.
- Update the iPhone and GitHub after tests. Update Sprint 4 Check-in Meeting 2 and the progress report only after results are known.

## Review focus

- A partial edit, late result or failed save must not appear saved or overwrite confirmed preferences.
- Blocking a source during an ANCS lookup or vibration must prevent later playback.
- A notification arriving during catalog reads must not produce mixed record bytes or unbounded refresh.
- An offline edit must apply only to its original bracelet; reconnect must recover the saved firmware state.
- Welcome must preserve sheets, notification routing and alarm behavior across background/inactive transitions.

## Tasks

### Task 1: Firmware policy and metadata

Files: new focused policy/catalog headers under `firmware/SmartifyBracelet`; extend `AncsAppFilter.h`, `AncsClient.h`, `PhoneNotifications.h`, `SmartifyBracelet.ino`; add host tests and update `scripts/test_firmware.sh`.

- [x] Write failing tests for calls/apps, bounded persistence, fragmented app names, stale controls, disconnect and active-source cancellation.
- [x] Implement the optional three-characteristic interface and the exact shared packet contract.
- [x] Run sanitized host suites and pinned Nano compilation; report RAM/flash and emit shared fixture vectors for Swift.
- [x] Review the firmware change and resolve findings before final integration.

### Task 2: Swift protocol, store and settings UI

Files: new `Sources/SmartifyCore/BraceletAlertSettings.swift` and tests; extend transport, mock, store, NotificationsView, SettingsView and DevicesView.

- [x] Write failing codec/transaction/persistence tests using exact contract values, including stale replies and per-bracelet isolation.
- [x] Implement serialized command/status/data handling, local desired preferences and confirmed firmware state.
- [x] Add Brace­let alerts navigation, call switch, discovered app switches, search, pending/error states and explicit unsupported/Demo states.
- [x] Add UI tests for per-app choices, disconnected edits, unsupported prototype and maximum Dynamic Type.

### Task 3: Welcome on entry

Files: SmartifyApp.swift, WelcomeView.swift, focused SmartifyCore entry-state helper and tests; existing Welcome UI tests.

- [x] Add failing entry-state tests for launch, background return, inactive interruption and timer cancellation.
- [x] Show the existing Welcome for 1.5 seconds on launch/background return; allow immediate skip and preserve current navigation. VoiceOver uses Continue.
- [x] Update Welcome UI tests; verify notification routing and background phone-alert behavior.

### Task 4: Integration and delivery

- [x] Run firmware, shared fixtures, Swift, simulator UI, Release and signed Debug builds.
- [x] Review code and inspect normal/large-text settings and Welcome captures.
- [x] Install on the user's iPhone; test Demo settings. Current-prototype compatibility was verified on the battery-powered bracelet earlier in this session.
- [x] Update build/hardware/validation guides; push the existing branch.
- [x] Refine Sprint 4 Check-in Meeting 2 to match Check-in Meeting 1 exactly; update the user's progress report using Sprint 2/3 formatting. Preserve existing team facts and distinguish completed tests from hardware work.

## Execution record

- Connection compatibility is already installed and pushed as `2bac28e`; baseline core 29 tests and simulator UI 25 tests passed. Physical 1F18 connection, medium vibration and disconnect passed; user confirmed motor output.
- Alert controls and entry Welcome are installed on iPhone 16 and pushed as `12b0917`. Validation: 51 Swift tests, 35 simulator UI cases, 17 sanitized firmware executables plus startup rollover, Nano compilation, Release build and physical iPhone Demo checks. The four original alarm records are preserved.
- Sprint 4 Check-in Meeting 2 and the personal progress report are updated. Native headings, list levels, checkbox glyphs, action-table shape and person chips match the requested templates. Topic 4 uses six short bullets.
