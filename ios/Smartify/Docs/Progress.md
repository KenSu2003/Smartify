> Historical iPhone-foundation record from before firmware integration. For the current branch status and reproducible checks, see [integration validation](../../../docs/Validation.md) and [Raul handoff](../../../docs/Raul-Handoff.md). Local `QA/` logs/screenshots referenced below are not part of the repository.

# SDD ledger — plan: docs/superpowers/plans/2026-10-18-iphone-foundation.md

Pre-flight: Task 2 consumes Task 1's validated packets and correlated transaction; Task 3 documents the same interface. No conflict found.

Ruling: Use an isolated new native folder because the course workspace is not a Git checkout. Do not initialize a remote or push.
Ruling: Implement inline under the existing user authorization, then one read-only final review.
Ruling: Preserve the v13 explorer as an offline resource with no BLE bridge; native screens own real connection and commands. Existing browser automation restriction remains in force.

Task 1: complete. Tests observed failing with missing packet/transaction implementation, then 7 tests passed. Swift Testing mutating captures were moved outside assertions. Desktop file-provider metadata caused an ad-hoc signing failure; external /tmp scratch build passed.
Task 2: complete. Native transport, store, UI, Xcode project and offline explorer implemented. Debug simulator and Release device-SDK builds passed. First native UI run exposed a real simulated-banner overlap at large text and two overly specific DeviceInfo queries; fixed safe-area ownership and query semantics. Final suite: 5 tests passed, including pending-request background cleanup and the large-text switch interaction. Native screenshots inspected. No local browser or WebView navigation used.
Task 3: complete. All six live GitHub heads checked against matching full snapshots; audit and Raul interface report written. One fresh read-only review found no Critical/Important static issue; corrected its alarm-state wording finding. Final 7 core + 5 native UI tests passed; resources, plist/project and Release mock-symbol checks passed. Physical firmware/radio/motor integration remains explicitly unverified and assigned in the handoff.

Ruling: PREVIEW has no automatic retry, narrowing the old generic configuration retry policy because duplicate motor actuation must not be inferred safe from a lost notification.
Ruling: capability bit 1 is a new, explicit agreement needed with Raul; the existing firmware is not compatible yet.
Ruling: native transport runs on the main serial queue for simple actor-safe UI coordination. @preconcurrency delegate conformances are justified by Core Bluetooth's explicitly selected main queue.
Ruling: no Git integration menu applies to this non-Git workspace; retain local project without inventing a branch or remote write authorization.
