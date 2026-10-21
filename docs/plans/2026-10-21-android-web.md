# Android and Web Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development. Track completed tasks below.

**Goal:** Deliver an installable Android app and an updated browser edition through the existing private GitHub branch.

**Architecture:** Native Android screens use a serialized Bluetooth transport and local preferences. Android system notifications pass through opt-in local source rules and an encrypted bracelet relay. Web uses a separate simulated model and the existing 3D resources.

**Tech Stack:** Java 17, Android API 36/min26, Gradle 8.13, AGP8.13.0, native Android views; JavaScript, Node tests and Python packaging; existing Nano firmware.

**Spec:** `docs/specs/2026-10-21-android-web.md`.

## Constraints
- Preserve the approved colors, English wording, compact actions and developer Welcome credits.
- Push the existing branch; retain the local iPhone signing changes.
- Keep notification content local and unstored; transmit category and UID only.
- Test Demo and protocol behavior; record physical Android/bracelet checks separately.

## Tasks
- [x] Implement and test encrypted Android relay, persistence, priority, duplicate/removal handling and unchanged iPhone behavior.
- [x] Build Android protocol, serialized GATT, event history, local notification rules and alarms; test malformed packets, late callbacks, disconnects and permissions.
- [x] Implement native Android screens, Demo mode, entry Welcome and packaged 3D detail.
- [x] Update Web status, connection/history/settings flows and responsive buttons; test persisted choices, reconnect and stale callbacks.
- [x] Build APK, run checks, inspect mobile/desktop interfaces, document install/hardware checks, prepare code and downloadable artifacts for the existing branch.
