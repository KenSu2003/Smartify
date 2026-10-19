# Smartify team demo — iPhone, Android and Web

Download the **feat/shared-platform-demo** branch from the private [KenSu2003/Smartify repository](https://github.com/KenSu2003/Smartify/tree/feat/shared-platform-demo): choose **Code → Download ZIP**, then extract the entire ZIP. Raul and Ken need their existing repository access. Do not download just `index.html` from the GitHub file viewer.

All interfaces are English. The same approved screenless bracelet, focused parts/wiring, prototype comparison, dynamic background and welcome credits are included. No front-end package installation, account setup or bracelet is required.

## Fastest: on a computer

Open **web/Smartify-Demo.html** in a desktop browser. It is a self-contained file with its scripts, icons and prototype photograph embedded; it does not need a server or internet. Bookmarking a file and browser-local saving depend on the browser's file-access policy. If state does not persist, use the local server below.

## On iPhone or Android

On a computer with Python 3.9 or later, open a terminal in the extracted repository:

```sh
python3 scripts/run_demo.py --lan
```

On Windows:

```powershell
py -3 scripts/run_demo.py --lan
```

Convenience launchers are also included: **Start-Demo.command** on macOS and **Start-Demo.cmd** on Windows. They start the same LAN mode. If macOS blocks a downloaded launcher, use the terminal command above. Python is only needed on the computer; install it from [python.org](https://www.python.org/downloads/) if missing.

1. Connect the phone and computer to the same trusted Wi-Fi network.
2. Keep the terminal window open. Copy the printed **Phone (same Wi-Fi)** URL into **Safari on iPhone** or **Chrome on Android**. Do not use `localhost` on the phone; that would refer to the phone itself.
3. The computer can also open the printed **Computer** URL.
4. Press **Ctrl+C** in the terminal when finished.

LAN mode makes only the demo's static files available to devices that can reach that port. It does not expose Git data, native code or the rest of the downloaded folder. There is no login on the local demo server. Keep it on a trusted network and do not forward its port through a router. A teammate elsewhere should download their own copy and start it on their computer.

For computer-only use, run `python3 scripts/run_demo.py` without `--lan`; it binds only to loopback.

## What each version does

| Version | How to run | Hardware capability |
|---|---|---|
| iPhone browser demo | Safari, using the computer's phone URL | Simulated only |
| Android browser demo | Chrome, using the computer's phone URL | Simulated only; no native APK in this delivery |
| Desktop web demo | Open the HTML file or the local URL | Simulated only |
| Native iPhone app | Open `ios/Smartify/Smartify.xcodeproj` in Xcode | Implemented BLE connection, device-info read and finite vibration command; real hardware acceptance remains pending |

Native iPhone setup and Debug simulation instructions are in [the iPhone README](../ios/Smartify/README.md). The browser demo's alarm and household status screens illustrate future interaction; they do not indicate those features are implemented in the native app or firmware. Browser playback animates the pattern; it does not vibrate the phone or bracelet. No web Bluetooth or native bridge is included.

## A five-minute walkthrough for Raul and Ken

1. **Welcome → Home.** Check the developer credits, quiet bracelet overview and visible simulation label. Welcome also advances automatically.
2. **Explore concept in 3D.** Drag to rotate; pinch to zoom on a phone. Use **View controls** for button alternatives. Tap the bracelet to preview a visual rhythm.
3. **Inside.** Select a component or its label. The view focuses on it and emphasizes related wiring; tap empty space to return to the overview. Use **Component** and **Show all** as keyboard alternatives.
4. **Photo ↔ 3D.** Keep the same component selected as the view transitions. The photographed prototype has five identifiable parts; the conceptual shell and strap have no photo counterpart. **Wiring** distinguishes documented signals from illustrative routes.
5. **Alarm.** Edit a sample wake-up time, save, and observe the simulated confirmation. Under **Home → Demo settings → Demo tools**, enable **Interrupt next save** to try recovery without losing the draft.
6. **Devices → Explore alert patterns.** Try the visual doorbell, smoke and wake-up patterns. Try **Reduce motion**, **Larger text** and the wallpaper scenes in **Demo settings**.

State is local to this browser and origin; devices do not sync. **Demo settings → Demo tools → Reset demo** restores example data. Alarm dates in this concept use Eastern Time; the automatic wallpaper follows the viewing device's local clock.

## Optional installed/offline mode

The server version includes a web manifest, local icons and a scoped service worker. Installation and service workers require a supported secure context: HTTPS, or localhost on the same computer. **A phone opening an ordinary HTTP LAN IP address does not receive service-worker offline mode.** That phone demo needs the computer running. Browser menus may offer a shortcut, which is not proof of offline support.

If the team later serves `web/public` through its own authenticated HTTPS host, Safari's **Share → Add to Home Screen** and Chrome's install option can provide an app-style launch where supported. No public site, certificate setup or tunnel is required for the current GitHub/LAN workflow. Do not disable browser security checks. See [MDN's installability guide](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable) and [service-worker secure-context requirements](https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API).

After updating a server-hosted copy, open it once while online to download the new release, close **all** Smartify tabs/installed windows, then reopen. The worker waits rather than reloading an active interaction. For the direct HTML file, replace it with the newly downloaded version. GitHub's file viewer itself does not run the demo.

## Troubleshooting

- **Phone cannot connect:** use the printed phone URL, confirm the same Wi-Fi, and allow Python/local-network access if your OS prompts. Campus/guest Wi-Fi may isolate devices; try a trusted home network or personal hotspot. If several phone URLs print, choose the computer's Wi-Fi IPv4 address rather than a VPN address.
- **Port busy:** append `--port 8766` and use the new URL.
- **Blank or missing model/photo:** extract the complete ZIP and open the correct branch's `web/Smartify-Demo.html`, or use the server. The page reports loading failure if its application scripts cannot initialize. Avoid opening `web/public/index.html` directly as a file; use the bundled HTML entry instead.
- **Old interface:** redownload this branch, then follow the update instructions above. Browser-local drafts can be cleared with Reset demo.
- **Text or motion feels uncomfortable:** use Larger text and Reduce motion. System Reduce Motion is also respected.

## Development and verification

`web/public` is the editable, ready-to-serve source. `web/Smartify-Demo.html` and `web/public/sw.js` are generated and checked in, so teammates can run without a build step. After editing a source asset:

```sh
python3 scripts/package_demo.py
python3 -m unittest discover -s web/tests -p 'test_*.py'
node --test web/tests/*.test.cjs
```

Node.js is required only for developer tests, not to run the demo. The packager needs only Python's standard library. The original authored v13 sources and adaptations are recorded in `source-provenance.json`; Lucide's bundled license is in `public/LUCIDE-LICENSE.txt`.

See [verification and remaining manual checks](../docs/Shared-Demo-Validation.md). Source and non-browser tests do not establish real Safari/Chrome rendering, touch performance or offline installation behavior.
