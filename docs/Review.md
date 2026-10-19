# Phone-link code review

The review covered commit `054c229`, the phone/firmware packet contract, and the pinned Arduino/SAMD dependencies.

## USB logging delayed motor scheduling

SAMD 1.8.14 serial readiness checks wait 10 ms, and USB writes can block while waiting for a reader. Running them during a preview delayed the next motor transition.

`tests/adapter_timing.cpp` runs the production sketch with a stalled USB sink. Before the fix, its first callback returned at simulated 8640 ms. After the fix, GO/STOP calls occur at 0/150/300/450 ms. Disconnect stops the motor before logging.

The fix queues diagnostics while a preview is active and sends at most one queued record per inactive loop. The queue holds 12 records. Overflow drops records and reports the count later. Serial input remains available so `exit` can stop a preview.

## Recovery wording

The BLE acceptance table now describes the current state: setup ends in Recovering mode with advertising off. Restoring household sensor reception requires the sensor receiver integration.

## Validation

The adapter regression, core tests and final firmware build pass. Physical motor timing, radio callbacks and sensor recovery are covered by the [bench guide](Bench-Guide.md).
