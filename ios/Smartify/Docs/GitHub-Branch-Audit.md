# GitHub branch audit — October 18, 2026

Repository: [KenSu2003/Smartify](https://github.com/KenSu2003/Smartify). The authenticated GitHub **Branches → All** view listed exactly six branches. Each branch's live commit link was checked. All five non-main heads match the complete source archives already retained in `docs/reviews/2026-10-18-github-snapshots/`; their archive hashes are recorded in `manifest.json`. Main's live tree contains README and LICENSE.

| Branch | Verified head | Relevant contents |
|---|---|---|
| [main](https://github.com/KenSu2003/Smartify/tree/main) | `825fb71aac65512d92faed5fcbfbaa38529e8bf7` | Repository introduction and license |
| [bracelet](https://github.com/KenSu2003/Smartify/tree/bracelet) | `ab53f5198322960224c2cc638881c3ef86713c1d` | PlatformIO motor/DRV2605L test; no phone BLE service |
| [acoustic_node](https://github.com/KenSu2003/Smartify/tree/acoustic_node) | `e89db8080b3fe2bed206b3c9460bf51775082322` | Acoustic-node firmware |
| [acoustic_demo](https://github.com/KenSu2003/Smartify/tree/acoustic_demo) | `b9deeabff7c1917c32e0f24d019d62b9c8a5405b` | Combined acoustic/alarm demonstration and upload script |
| [doorbell-node](https://github.com/KenSu2003/Smartify/tree/doorbell-node) | `0116c73a0743027de88a185d5ce43410ed9eb30a` | Doorbell bench sketch, button logic and tests |
| [fire-alarm](https://github.com/KenSu2003/Smartify/tree/fire-alarm) | `2a0ac4a2724c931a7be7559d3b74abe101a7fb1a` | Experimental alarm stimulus and serial test |

Recursive inspection of the matching full snapshots found no Swift source, Xcode project/workspace/scheme, Swift package, Flutter application, or implementation of the proposed `19B20000` phone service. Source searches included `SwiftUI`, `CBCentralManager`, `CBPeripheralManager`, `DeviceInfo`, `PREVIEW`, and the service prefix. The bracelet implementation drives effect 14 using blocking test loops; it is not yet an application-command receiver.

**Conclusion:** the requested native iPhone app and compatible phone-to-bracelet interface are absent from every current branch. The new `ios/Smartify` project is local work created after this inspection, not an existing GitHub feature. No remote branch, commit or pull request was created. The local Sprint 3 Mac receiver is a doorbell test tool; it is not an iPhone app and is not present in the current remote doorbell branch.

Scope: current branch tips, not every deleted branch, historic commit, fork or unmerged external contribution. This report is tied to the exact commits above; subsequent pushes require another check.
