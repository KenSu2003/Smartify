# iPhone foundation milestones — October 18, 2026

This record covers the iPhone app before the matching firmware was added. Current results are in [integration validation](../../../../docs/Validation.md).

1. Implemented packet validation and preview transactions. Seven initial Swift tests passed.
2. Added Core Bluetooth transport, app state, SwiftUI views and the local explorer. Simulator and Release device-SDK builds passed.
3. Fixed the simulation banner's layout at large text sizes. Five native UI tests passed, including background cancellation and switching back to real mode.
4. Reviewed the six prototype branches and documented the phone BLE contract.
5. Changed the Alarm page to show feature availability rather than imply a saved bracelet state.

## Design decisions

- Native code owns BLE; the local explorer handles model interaction.
- A preview requires a manual request. Timeout leaves its result unconfirmed.
- Capability bit 1 enables finite preview. Bit 0 represents verified concurrent sensor reception.
- Core Bluetooth delegates run on the main queue to coordinate with UI state.
- Build output uses `/tmp` to avoid Desktop file-provider signing metadata.
