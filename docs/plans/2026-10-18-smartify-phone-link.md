# Smartify phone-link implementation plan

Spec: ../specs/2026-10-18-smartify-phone-link.md

## Global constraints
English product/docs, preserve design and screenless hardware, no web demo automation, no main merge, no unidentified hardware flash. Work in implementations/smartify-phone-link, separate from original prototypes. Use /tmp build outputs. User authorized implementation and development-branch sharing; Git CLI login is currently pending.

### Task 1: Portable firmware and shared protocol tests
Create firmware/SmartifyBracelet/PhoneLink.h and tests/phone_link.cpp. Write host tests against behavior, observe RED, implement pure packet/session/scheduler code and observe GREEN. Add canonical fixtures consumable by Swift/C++. Expected: all boundary, packet and lifecycle assertions pass under sanitizers; no motor output from invalid/replayed requests.

### Task 2: Arduino adapter and iPhone integration
Create SmartifyBracelet.ino, pinned sketch.yaml, firmware README and bench guide. Use real ArduinoBLE and Adafruit libraries, HCI random boot nonce, stable board identity, explicit serial entry, no blocking delay loops. Compile for arduino:samd:nano_33_iot. Add Swift cross-language fixture tests and firmware integration docs; retain existing UI. Expected: ARM build succeeds, shared fixtures pass, native core/UI tests and Release SDK build pass. Hardware-only evidence remains pending until physical equipment is connected.

### Task 3: Review and GitHub development branch
Create reproducible run scripts, integration checklist, provenance and validation record. Run final read-only reviewer over the full implementation; fix important issues with regressions. If GitHub CLI becomes authenticated, clone existing main into isolated checkout, copy reviewed changes, commit and push a dedicated branch. Otherwise finish tested local branch and record precise authentication blocker; do not pretend upload happened. Expected: verified branch URL and commit if uploaded; no main mutation.

## Review Focus
Packet validation before motor output; stale/replayed commands; cache eviction; nonblocking timing rollover and delayed ticks; disconnect and timeout; truthful capabilities and hardware limitations; native compatibility; build reproducibility and branch contents. Do not claim physical device or BLE integration tests from host mocks.
