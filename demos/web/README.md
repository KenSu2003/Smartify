# Smartify browser demo

Download the **main** branch from the private [Smartify repository](https://github.com/KenSu2003/Smartify/tree/main): choose **Code → Download ZIP**, then extract the entire ZIP. Use an account with access to the repository. Keep the extracted folder intact.

The English browser edition uses the native app's smoked-black, platinum and moon-white palette. Home shows connection status and recent events. The desktop layout uses a sidebar and wider content; phones use four bottom tabs. No front-end package installation, account setup or bracelet is required.

## Fastest: on a computer

Open **demos/web/Smartify-Demo.html** in a desktop browser. It is a self-contained file with its scripts, icons and prototype photograph embedded; it does not need a server or internet. Bookmarking a file and browser-local saving depend on the browser's file-access policy. If state does not persist, use the local server below.

## On iPhone or Android

On a computer with Python 3.9 or later, open a terminal in the extracted repository:

```sh
python3 demos/web/run_demo.py --lan
```

On Windows:

```powershell
py -3 demos/web/run_demo.py --lan
```

Convenience launchers are also included: **demos/Start-Demo.command** on macOS and **demos/Start-Demo.cmd** on Windows. They start the same LAN mode. If macOS blocks a downloaded launcher, use the terminal command above. Python is only needed on the computer; install it from [python.org](https://www.python.org/downloads/) if missing.

1. Connect the phone and computer to the same trusted Wi-Fi network.
2. Keep the terminal window open. Copy the printed **Phone (same Wi-Fi)** URL into **Safari on iPhone** or **Chrome on Android**. Do not use `localhost` on the phone; that would refer to the phone itself.
3. The computer can also open the printed **Computer** URL.
4. Press **Ctrl+C** in the terminal when finished.

LAN mode makes only the demo's static files available to devices that can reach that port. The server serves `demos/web/public` without a login. Use it on a trusted local network and keep router port forwarding off. A teammate elsewhere should download their own copy and start it on their computer.

For computer-only use, run `python3 demos/web/run_demo.py` without `--lan`; it binds only to loopback.

## What each version does

| Version | How to run | Connection mode |
|---|---|---|
| iPhone browser demo | Safari, using the computer's phone URL | Simulated |
| Android browser demo | Chrome, using the computer's phone URL | Simulated browser edition |
| Desktop web demo | Open the HTML file or the local URL | Simulated |
| Native iPhone app | Open `apps/ios/Smartify/Smartify.xcodeproj` in Xcode | BLE connection, device-info read and finite vibration command |

Native iPhone setup and Debug simulation instructions are in [the iPhone README](../../apps/ios/Smartify/README.md). Every browser connection, scan, vibration, alert and alarm confirmation is simulated. The browser never requests Bluetooth or system notification access. Use a native app for hardware integration.

## A five-minute team walkthrough

1. **Welcome → Home.** Welcome shows Tianji Li, Ken Su and Raul Ng Tang, then advances after 2.5 seconds, appears again after returning from a background tab, and preserves the current screen and alarm draft. Keyboard focus pauses automatic entry; **Continue** continues immediately.
2. **Bracelet → Scan → select Smartify Bracelet → Connect.** View sample device information. Try **Test vibration**, **Refresh history** and **Disconnect**. Scanning and connecting are explicit actions.
3. **Bracelet alerts.** Independently toggle Calls, Messages, WhatsApp, Mail, Doorbell, Sound, Fire alarm and Alarm. While disconnected, changes say **Queued for connection**. Connect to see **Saving…**, then **Saved** only after simulated confirmation. Repeated or late callbacks cannot overwrite newer choices.
4. **History.** Choose a source and select **Simulate alert** while connected. Disabled sources are suppressed after their setting is confirmed. Refresh merges events by ID, so repeated refreshes do not duplicate them. Disconnect or reload to inspect saved history offline.
5. **Alarms.** Edit the sample wake-up time, save, and observe the simulated confirmation. Under **Home → Settings → Demo tools**, enable **Interrupt next save** to try recovery without losing the draft. Reconnect checks whether the earlier write succeeded.
6. **Bracelet → Alert guide.** Preview doorbell, fire and wake-up rhythms on screen. In **Settings**, try Reduce motion, Larger text and the wallpaper scenes. System Reduce Motion is respected.

State is local to this browser and origin; devices do not sync. History stores up to 100 source/time records, without notification titles or bodies. Connections always restart disconnected after a reload. **Settings → Demo tools → Reset demo** restores example data. Alarm dates use Eastern Time; the automatic wallpaper follows the viewing device's local clock. Saved history is available offline whenever the demo itself is accessible; offline app loading depends on the delivery method below.

## Developer model

Add `?developer=1` to the demo URL, then open **Settings → Bracelet model**. The 3D model, wiring and prototype photo are hidden in the regular demo.

## Optional installed/offline mode

The server version includes a web manifest, local icons and a scoped service worker. Installation and service workers require a supported secure context: HTTPS, or localhost on the same computer. **HTTP LAN access requires the computer to stay running.** Offline caching requires HTTPS on the phone. A browser shortcut alone provides a launch icon.

If the team later serves `demos/web/public` through its own authenticated HTTPS host, Safari's **Share → Add to Home Screen** and Chrome's install option can provide an app-style launch where supported. The current GitHub/LAN workflow runs directly over the local network. See [MDN's installability guide](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable) and [service-worker secure-context requirements](https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API).

After updating a server-hosted copy, open it once while online to download the new release, close **all** Smartify tabs/installed windows, then reopen. The worker waits rather than reloading an active interaction. For the direct HTML file, replace it with the newly downloaded version. GitHub's file viewer itself does not run the demo.

## Troubleshooting

- **Phone cannot connect:** use the printed phone URL, confirm the same Wi-Fi, and allow Python/local-network access if your OS prompts. Campus/guest Wi-Fi may isolate devices; try a trusted home network or personal hotspot. If several phone URLs print, choose the computer's Wi-Fi IPv4 address rather than a VPN address.
- **Port busy:** append `--port 8766` and use the new URL.
- **Blank or missing model/photo:** extract the complete ZIP and open the correct branch's `demos/web/Smartify-Demo.html`, or use the server. The page reports loading failure if its application scripts cannot initialize. Avoid opening `demos/web/public/index.html` directly as a file; use the bundled HTML entry instead.
- **Old interface:** redownload this branch, then follow the update instructions above. Browser-local drafts can be cleared with Reset demo.
- **Text or motion feels uncomfortable:** use Larger text and Reduce motion. System Reduce Motion is also respected.

## Development and verification

`demos/web/public` is the editable, ready-to-serve source. `demos/web/Smartify-Demo.html` and `demos/web/public/sw.js` are generated and checked in, so teammates can run without a build step. After editing a source asset:

```sh
python3 demos/web/package_demo.py
python3 -m unittest discover -s demos/web/tests -p 'test_*.py'
node --test demos/web/tests/*.test.cjs
```

Node.js is required only for developer tests, not to run the demo. Tests use Node's standard library. `session.js` owns simulated connection, deduplication and alert state; `session-views.js` renders those screens. `core.js` keeps alarm draft and recovery behavior separate. The script integration harness checks route restoration, Welcome timing, saved preferences and alarm recovery without claiming browser layout coverage. The packager needs only Python's standard library and regenerates the standalone CSP hashes and atomic offline cache. The original authored v13 sources and adaptations are recorded in `source-provenance.json`; Lucide's bundled license is in `public/LUCIDE-LICENSE.txt`.

See [verification and remaining manual checks](../../docs/Shared-Demo-Validation.md). Manual checks include Safari and Chrome at phone and desktop widths, keyboard focus through Welcome and settings, 3D drag/focus/photo selection, touch targets, and HTTPS offline installation. These checks require a browser or physical phone; the Node harness does not cover them.

## Voice control

Open **Settings → Voice control** for setup and example commands. Enable iPhone Voice Control or Android Voice Access in system accessibility settings. Controls have spoken names, including icon-only buttons.

Welcome uses a slowly rotating galaxy background, developer credits and a plain **Continue** action. Reduced motion keeps the galaxy still.

Development tools are available at `?developer=1`: simulated event creation, save interruption, reset and the bracelet model. The browser edition uses simulated device data.
