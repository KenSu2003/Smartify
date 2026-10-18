> Historical iPhone-foundation record from before firmware integration. For the current branch status and reproducible checks, see [integration validation](../../../docs/Validation.md) and [Raul handoff](../../../docs/Raul-Handoff.md). Local `QA/` logs/screenshots referenced below are not part of the repository.

# Smartify iPhone foundation

User-authorized scope: preserve the approved v13 appearance and English interface; create an iPhone project with real bracelet discovery/connection, DeviceInfo read and one finite vibration request; document the firmware interface for Raul. No firmware flashing or GitHub publication is included.

## Design and architecture

iOS 17+, SwiftUI, Core Bluetooth, Foundation, WebKit; no third-party native dependencies. Smoked black, platinum silver, moon white; native Home / Alarm / Devices navigation. Home retains the bracelet hero and restrained status, with the v13 interactive explorer and its existing Lucide icons bundled locally. Alarm remains visibly unavailable in this increment; no fake saved alarm or sensor health. A debug-only simulated transport requires explicit opt-in and is labeled throughout.

`SmartifyCore` owns validated 20-byte packets and the finite preview transaction. Native app code owns the main-queue Core Bluetooth delegates, observable session, and SwiftUI views. A local resource contains only the existing concept explorer, not live BLE controls. The web content has no native command bridge and external navigation is denied.

Only the proposed bracelet service `19b20000-e8f2-537e-4f6c-d104768a1214` is scanned. It is separate from the sensor service. Ready requires service + characteristic property validation, successful result subscription, and valid DeviceInfo. Preview operation 4, value 2 (one finite doorbell pattern), follows the prior 20-byte contract. Capability bit 1 is newly proposed to indicate finite preview support; no undocumented firmware capability is inferred. Firmware success means command acceptance, not physical vibration or wearer perception.

## Reliability

Scan 10 s, connection/handshake 12 s, command result 3 s. No automatic command retry, no automatic connection to arbitrary devices, no simulated fallback. One command in flight; request IDs never reused in a connection. Ignore stale/mismatched results. Disconnect, radio loss and app backgrounding clear readiness and stop scanning/connection; an in-flight preview becomes unconfirmed. A GATT write callback never implies application success. Missing services/properties, bad packets, denied permission, Bluetooth off, timeout and firmware BUSY produce English recovery messages.

## Validation

Swift package tests exercise byte vectors, validation, transaction correlation, duplicate starts, deadline and disconnect boundaries. Build the Xcode app for simulator and device SDK without signing; run native UI tests using explicit debug simulation. Inspect native Home/Devices screenshots and large text. Existing browser-navigation restriction remains: do not automate or navigate the bundled explorer in a browser or WebView to bypass it. Real radio, physical motor output and existing explorer rendering in WKWebView remain hardware/manual checks.

## Execution decisions

The course directory is not a Git checkout and GitHub CLI is not authenticated. Work in this new isolated `ios/Smartify` directory; do not create a remote branch or infer write authorization from the request to inspect GitHub. GitHub was read via the existing authenticated browser. Native implementation is performed inline; one final read-only reviewer checks the result. The user's instruction authorizes implementation without another design approval gate.
