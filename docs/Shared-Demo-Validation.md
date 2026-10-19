# Shared demo validation

## Verified in this implementation

- Distribution/resource tests: the server entry's local script, stylesheet, manifest and icon references exist; the standalone HTML has no external resource dependencies; its embedded JPEG equals the source prototype photo.
- Pure JavaScript tests: alarm state/draft/readback recovery, appearance scenes, welcome timing, motion cancellation, signal progression, selected wiring links and photo target geometry.
- Worker handler tests in Node (no browser): offline index/photo retrieval under a subpath, pass-through for other origins/unknown files/non-GET requests, scope-specific old-cache cleanup, and failed installation when a required asset is absent.
- Local-server tests use disposable fixtures, not the demo: GET/HEAD, JavaScript/manifest types, no-cache/nosniff headers, missing-resource 404, unsupported POST, no directory listings, hidden files, traversal and escaping symlinks.
- Generated outputs are reproducible; script syntax and standalone CSP hashes are checked. The launcher's help works outside the repository directory.
- A fresh Git archive extracted outside the course workspace passes the suite and regenerates an identical standalone file.
- A Windows CP1252 filesystem-default regression first reproduced mismatched inline-script hashes. Explicit UTF-8 reads and byte-exact LF writes now preserve valid CSP hashes; the regression passes.

The package tests were first run against missing deliverables, then passed with the implementation. Server and worker tests likewise failed before their implementations existed. The native iPhone and firmware files are unchanged from the preceding verified foundation; their earlier results are in [Validation.md](Validation.md).

Final verification: **25 Node checks and 6 Python checks passed**. An independent read-only review identified the Windows regeneration issue above, which was fixed; no other actionable issues were reported. Actual Windows execution remains unverified.

## Manual acceptance still needed

No local demo, alternate-server UI or bundled WebView was navigated or automated, following the standing restriction. Consequently these are **not claimed as tested**:

| Platform | Team check |
|---|---|
| iPhone Safari | Safe areas, portrait/landscape, 3D drag/pinch, focused part and photo transitions, keyboard/picker behavior, VoiceOver and Larger text |
| Android Chrome | The same flow, TalkBack, viewport/keyboard resizing and low-power device performance |
| Desktop Safari/Chrome/Edge | Direct-file launch, browser-local persistence policy, keyboard navigation, layout and animations |
| Windows launcher | `Start-Demo.cmd` on an actual Windows installation with Python 3 |
| Secure-context installation | Manifest/install UI, storage quota failures, actual browser worker lifecycle and reopen/offline behavior |
| Private/LAN access | Raul/Ken repository permissions, download on their machines, firewall and Wi-Fi isolation |

The code supplies responsive browser editions for iOS and Android, plus the existing native iPhone project. No native Android application/APK or cross-platform hardware BLE implementation was added. No real alarm, household alert, battery reading, radio transaction or motor movement is verified by this browser demo.
