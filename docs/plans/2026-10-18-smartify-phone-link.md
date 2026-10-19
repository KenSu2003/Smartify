# Phone-link implementation plan

Requirements: [phone-to-bracelet specification](../specs/2026-10-18-smartify-phone-link.md).

## 1. Firmware core

Implement packet encoding, validation, eight-result cache, setup deadlines and the finite preview scheduler. Test malformed packets, duplicate and old IDs, timing boundaries, rollover and cancellation with sanitizers.

## 2. Arduino and iPhone integration

Add the ArduinoBLE/DRV2605L adapter and pinned sketch profile. Use a stable source ID, random boot session and serial setup entry. Compile for Nano 33 IoT. Add shared C++/Swift packet fixtures. Run native core/UI tests and a Release SDK build.

## 3. Review and delivery

Document build commands, protocol, source revisions and hardware integration tasks. Review packet handling, scheduler timing, disconnect behavior and app compatibility. Fix findings with regression tests. Publish a dedicated GitHub development branch and record the commit.

## Physical acceptance

Install the app and firmware, then run the [bench guide](../Bench-Guide.md). Record motor timing, radio behavior and sensor-recovery measurements separately from software tests.
