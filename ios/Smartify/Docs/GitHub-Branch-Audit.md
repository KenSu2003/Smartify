# GitHub branch audit — October 18, 2026

Repository: [KenSu2003/Smartify](https://github.com/KenSu2003/Smartify). This audit was taken before the iPhone and shared-demo branches were created. GitHub listed the six prototype branches below. Their commit IDs were checked against source snapshots retained in the course workspace.

| Branch | Verified head | Relevant contents |
|---|---|---|
| [main](https://github.com/KenSu2003/Smartify/tree/main) | `825fb71aac65512d92faed5fcbfbaa38529e8bf7` | Repository introduction and license |
| [bracelet](https://github.com/KenSu2003/Smartify/tree/bracelet) | `ab53f5198322960224c2cc638881c3ef86713c1d` | PlatformIO motor/DRV2605L test; no phone BLE service |
| [acoustic_node](https://github.com/KenSu2003/Smartify/tree/acoustic_node) | `e89db8080b3fe2bed206b3c9460bf51775082322` | Acoustic-node firmware |
| [acoustic_demo](https://github.com/KenSu2003/Smartify/tree/acoustic_demo) | `b9deeabff7c1917c32e0f24d019d62b9c8a5405b` | Combined acoustic/alarm demonstration and upload script |
| [doorbell-node](https://github.com/KenSu2003/Smartify/tree/doorbell-node) | `0116c73a0743027de88a185d5ce43410ed9eb30a` | Doorbell bench sketch, button logic and tests |
| [fire-alarm](https://github.com/KenSu2003/Smartify/tree/fire-alarm) | `2a0ac4a2724c931a7be7559d3b74abe101a7fb1a` | Experimental alarm stimulus and serial test |

These snapshots contain the hardware prototypes. The bracelet branch runs effect 14 in blocking test loops. The native app and `19B20000` phone service were added later on `feat/iphone-bracelet-link`.

## Current location

The native iPhone app and phone-link firmware were added after this audit on [feat/iphone-bracelet-link](https://github.com/KenSu2003/Smartify/tree/feat/iphone-bracelet-link). The [feat/shared-platform-demo](https://github.com/KenSu2003/Smartify/tree/feat/shared-platform-demo) branch also includes the browser demo and team launchers.

The table above records the prototype revisions inspected on October 18, 2026.
