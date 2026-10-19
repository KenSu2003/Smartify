# Shared demo implementation plan

Requirements: [shared demo specification](../specs/2026-10-18-shared-demo.md).
Base commit: `abd6e38726afe059ec6be82e085f0936f630b4aa`.
Branch: `feat/shared-platform-demo`.

## 1. Browser package

Import the approved v13 scripts, photo and icons. Replace the chat-widget bridge with local storage. Add a responsive shell, simulation label, safe-area spacing, app manifest and scoped offline cache. Generate `web/Smartify-Demo.html` from `web/public`.

Check resource references, embedded photo bytes, script hashes, deterministic output, app state and worker cache behavior.

## 2. Team launchers

Add `scripts/run_demo.py`, with loopback by default and optional `--lan`. Serve files within `web/public`, validate request paths and report startup errors. Add Mac/Windows launchers and English setup instructions.

Test the server using temporary files. Verify content types, missing paths, directory listing rejection and path confinement. Run packaging tests from a fresh repository archive.

## 3. Review and delivery

Review cache updates, storage separation, file packaging, server paths and download instructions. Validate mobile layout rules through source inspection; team testing covers browser rendering and gestures. Publish the reviewed development branch and link its README.

## Check commands

```sh
python3 scripts/package_demo.py
python3 -m unittest discover -s web/tests -p 'test_*.py'
node --test web/tests/*.test.cjs
```
