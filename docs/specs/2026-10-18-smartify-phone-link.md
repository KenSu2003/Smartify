# Smartify phone-to-bracelet implementation

Implement the user-approved next integration milestone: preserve the existing English iPhone UI, supply the missing Nano 33 IoT phone BLE peripheral, share a development branch, and prepare a repeatable real-device bench check. Authority: the user asked to implement the previously proposed next steps; no further design approval is required.

## Scope

Reuse the existing native project and 20-byte Raul-BLE-Interface contract. Build a standalone, explicitly labelled bench firmware for the screenless Nano 33 IoT + DRV2605L/ERM prototype from bracelet branch ab53f51. No guessed GPIO. Serial `setup` opens a bounded 30-second idle / 60-second absolute phone window; serial `exit` closes it. No automatic motor output on boot. The original prototype is preserved. Device identity is stable from board identity; a controller-generated random boot nonce must be nonzero or setup stays disabled. No sensor-concurrency capability.

Provide Read DeviceInfo, Write Command, Read+Notify Result, strict packets, correlated results, eight cached responses and monotonic IDs, finite nonblocking two-trigger preview, stop on disconnect/timeout, and a household-priority integration hook. Retain Raul's ERM/library1/effect14 configuration; do not claim that effect duration equals the 150ms trigger window. No unverified RTP settings. Report adapter initialization failure without enabling preview.

The current bracelet has no sensor receiver or known physical setup button. This increment must not fabricate either. Returning from setup leaves a stopped, non-advertising Recovering state; a later verified sensor adapter may mark Normal. This is a phone-link bench build, not the full household-alert firmware. Sensor recovery and radio concurrency require the earlier F0 hardware/topology gate.

## Acceptance

Host tests cover vectors, malformed lengths/fields, finite scheduler boundaries and missed ticks, rollover, busy, duplicate and old-ID replay, setup limits, disconnect/preemption. Compile against pinned Arduino SAMD and libraries. Cross-language vectors are read by Swift and C++ consumers. Existing native tests/builds remain green. A development branch contains source, tests, reproducible commands and Raul's remaining hardware checklist. Real installation/vibration is complete only after known physical devices are available and actual evidence is recorded.
