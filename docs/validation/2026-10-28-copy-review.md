# Interface copy review — October 28, 2026

Reviewed the iPhone, Android and browser interfaces against their current code.

## Changes

- Removed repeated instructions, slogans and component descriptions.
- Kept connection state, sync time, event names and recovery actions.
- Removed “Verified” from Device details; that value came from a firmware capability flag.
- Kept “Request sent” separate from “Request accepted.” Neither means measured motor output.
- Removed the last receiver snapshot from Home and History. Those pages show the last sync time and saved events.
- Replaced sensor connection wording with receiver status. Household events use broadcasts.
- Removed obsolete instructions to enter phone setup mode before scanning.
- Kept simulation labels, notification permissions and the foreground connection requirement for iPhone alarm vibration.
- Kept the 3D model, component focus, prototype photo and wiring table. Dashed wiring remains labeled conceptual.

## Validation

- iPhone core: 38 XCTest tests and 13 Swift Testing tests passed.
- iPhone UI: six flows passed; notification text and Inside gestures passed a second check after final edits.
- iPhone: simulator and signed device builds passed.
- Android: 21 unit tests passed; lint completed with zero errors; Debug APK built.
- Web: 43 JavaScript tests and six Python tests passed; portable HTML regenerated.
- Reviewed iPhone screenshots at normal and accessibility text sizes, plus the browser explorer.

Device installation is pending an iPhone connection. Hardware behavior was not changed in this update.
