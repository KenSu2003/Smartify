# Household event integration

The bracelet receives household events directly over BLE advertisements. The phone keeps the current interface and reads the existing event journal.

## Behavior

- Doorbell: medium rhythm, 300 ms period; sound: slow, 600 ms; fire: fast, 150 ms. Each plays for five seconds using ERM library 1, effect 14 and a 50% command duty cycle.
- Fire preempts doorbell and sound. Doorbell preempts sound. Household alerts preempt phone alerts and manual previews. Keep four waiting events, ordered by priority and arrival; expire queued events after ten seconds. Log skipped events as Received, completed requests as Vibration requested and preempted requests as Interrupted.
- Ordinary ANCS notifications are identified by AppIdentifier before playback. Smartify notifications stay visible on iPhone and are filtered from bracelet relay; calls keep their immediate category path.
- Repeated advertisements do not restart playback. Track the highest event counter for the 16 most recently seen source/boot pairs. The journal keeps 32 completed outcomes.
- A 24-byte manufacturer payload carries development company ID 0xFFFF, signature SF, version 1, event kind, source ID, 64-bit boot nonce, event counter and two reserved zero bytes. All numbers are little endian. Kind 0 is idle, 1 doorbell, 2 fire, 3 sound. Active events require nonzero identities and counters. Idle packets update presence only.
- Updated doorbell and acoustic firmware broadcast this payload for five seconds. The acoustic detector retains the existing thresholds. A sustained sound or fire episode produces one event, rearmed after five seconds without that condition. Fire takes precedence over generic sound. Doorbell presses each get a new counter.
- Existing names SMARTIFY-XXXXXXXX-001/002/003 remain readable through an edge-based compatibility path. They lack event IDs; repeated events during the same active interval merge. Prefer the numbered payload when present.
- Scan with duplicates enabled. Advertising callbacks copy bounded data only; scheduling and motor commands run in the main loop. Successful scan startup sets receiver Ready. Capability bit 0 remains clear until SMARTIFY_CONCURRENT_RADIO_VERIFIED is enabled after the hardware checklist passes. Scan failure reports Recovering and retries while the motor is idle. Real radio coexistence and latency require bench measurement.
- The receiver accepts nearby Smartify broadcasts. Source authentication and enrollment are separate work.

## Validation

Host tests cover packet validation, exact motor rhythms, duplicates, reordered counters, source restarts, priority, bounded queues, time rollover, idle rearming, real sketch callback-to-journal flow, phone coexistence and scan recovery. Compile all three Nano sketches. Run Swift protocol tests and build the unchanged iPhone interface. Supply a hardware checklist and a CSV power measurement template. Physical motor output, soldering, radio range, classifier accuracy and battery runtime require equipment.
