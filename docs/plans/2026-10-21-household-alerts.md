# Household event integration plan

Goal: receive sensor events, play distinct patterns and sync their outcomes to the existing App.
Architecture: bounded advertisement decoder and event scheduler, main-loop hardware adapter, shared node broadcast format.
Stack: ArduinoBLE 1.4.1, SAMD 1.8.14, C++11, existing SwiftUI/Core Bluetooth App.
Spec: docs/specs/2026-10-21-household-alerts.md

## Global constraints

Preserve the three motor rhythms, English UI, current design and personal Xcode signing settings. Work on feat/shared-platform-demo. Keep software results separate from physical measurements.

## Review Focus

Check callback reentrancy, motor ownership across disconnect and ANCS discovery, malformed advertisement fallback, stale queued events, source reboot deduplication, scan retry blocking, broadcast payload size and acoustic fire/sound transitions. Check that reported receiver state follows actual scan startup and that journal outcomes describe motor requests accurately.

### Task 1: Household protocol and scheduler

Interfaces: SensorPacket, HouseholdAlerts, EventJournal; advertisement kind maps directly to journal kind.
1. Add failing host tests for packet rejection, duplicate/reordered delivery, all three motor traces, preemption, queue bounds, expiry and clock wrap. Expected: missing implementation fails.
2. Implement the bounded decoder and scheduler. Expected: all new tests pass under address/undefined sanitizers.
3. Run scripts/test_firmware.sh and commit the core and tests. Expected: green firmware suite.

### Task 2: Receiver and node integration

Interfaces: Task 1 scheduler consumes copied advertisement bytes; adapter sets priority and drives DRV2605; source nodes emit SensorPacket.
1. Add failing production-sketch tests for discovery-to-vibration-to-sync, duplicate broadcasts, scan failure/retry and phone disconnect during a household alert. Expected: missing receiver behavior fails.
2. Integrate scanning, main-loop scheduling, priority ownership and receiver state. Add numbered broadcast helpers, doorbell firmware and an acoustic integration variant using the existing detector.
3. Test source event episodes and byte payloads; compile all three sketches. Expected: host suite and Nano builds pass.
4. Commit receiver, sources and tests.

### Task 3: Handoff and end-to-end verification

Interfaces: existing App decodes the event journal and capability bit; hardware tests consume the three sketches and measurement template.
1. Update protocol, build instructions and hardware checklist. Add a power measurement CSV template with measured-value fields left empty.
2. Run firmware suite, Swift core suite and iPhone build. Expected: all pass. Keep existing UI because capability and event codecs already support this receiver.
3. Review final changes, fix important findings with regression tests, then push the existing branch. Expected: remote SHA matches local HEAD; personal signing edit remains unstaged.
