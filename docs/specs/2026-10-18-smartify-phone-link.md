# Phone-to-bracelet requirements

Preserve the English iPhone interface and add the Nano 33 IoT BLE service for connection, device information and one finite vibration request.

## Firmware

- Use the 20-byte [BLE contract](../../apps/ios/Smartify/Docs/Bracelet-BLE-Interface.md).
- Keep the screenless Nano 33 IoT / DRV2605L / ERM design from `bracelet@ab53f51`.
- Open setup with serial `setup`; close it with `exit`, disconnect, 30 seconds of command inactivity or 60 seconds total.
- Generate a stable board source ID and a nonzero boot session. Enable setup after radio and identity initialization succeed.
- Validate packets before output. Cache eight results, reject old IDs and return BUSY during an active preview.
- Use library 1 / effect 14 with GO/STOP at 0/150/300/450 ms. Measure the physical waveform on hardware.
- Stop preview on disconnect, timeout or higher-priority alert.
- End setup in Recovering mode with advertising off. Add Normal mode when the sensor receiver is integrated and ready.

## Acceptance

Run host tests for packet validation, scheduler boundaries, rollover, duplicate handling, setup limits and cancellation. Compile with pinned Arduino dependencies and compare C++ packets with the Swift codec. Run native app tests and a Release build. Publish source, tests and the [bench checklist](../Bench-Guide.md) on a development branch. Complete physical acceptance by recording real radio and motor measurements.
