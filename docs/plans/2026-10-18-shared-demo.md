# Shared Smartify Demo Implementation Plan

Spec: ../specs/2026-10-18-shared-demo.md
Base: abd6e38726afe059ec6be82e085f0936f630b4aa

## Global constraints
English product/docs; Chinese conversation. Approved v13 design. No local demo/browser automation, no BLE in web, no public hosting. Execute inline. The dedicated integration checkout is clean; use feat/shared-platform-demo and leave native/firmware files intact.

## Task 1: Portable browser distribution
Import the authored v13 sources and bundled icons/photo, with provenance. Remove widget-only state integration; use a dedicated local storage key. Build an external-script index with strict CSP and persistent simulation label, responsive safe-area styles, app manifest and scoped offline cache. Generate a self-contained desktop HTML entry with no network dependencies. Add meaningful packaging and cache tests first; confirm missing deliverables fail, then pass.
Interfaces: web/public/index.html and relative resources; web/Smartify-Demo.html; scripts/package_demo.py.
Validation: python3 -m unittest discover -s web/tests -p 'test_*.py'; node --test web/tests/*.test.cjs; node --check for all JS.

## Task 2: Team launcher and handoff
Add a dependency-free local server with loopback default, explicit LAN mode, clear URLs, limited document root and errors. Verify path confinement, no directory listing, correct content types and headers using disposable fixtures. Add Mac/Windows launchers and English iPhone/Android/desktop instructions, test matrix and known limits. Update root README.
Interfaces: scripts/run_demo.py, web/public; user downloads the entire branch ZIP.
Validation: same suite as Task 1; packaging reproducibility and launcher --help from outside repository. Do not launch/navigate the actual demo.

## Review Focus
Check offline update coherence and cache scope; direct-file CSP/image loading; app storage isolation; server path confinement (including URL encoding and symlinks); all run commands on a freshly downloaded ZIP; narrow/mobile layout and animation DOM expectations by source inspection. Explicitly separate verified checks from untested browser/device behaviors.

## Delivery
One fresh-context branch review, fix Important issues, commit and publish feat/shared-platform-demo using the authenticated GitHub Desktop session. Verify remote commit and provide branch/quickstart links. No teammate messages or invitations.
