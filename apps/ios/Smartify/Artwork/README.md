# App icon artwork

The icon shows a silver screenless bracelet, vibration arcs, a blue signal trail from a warmly lit home, and the SMARTIFY wordmark. Preserve this illustrated household-alert story when revising the icon.

The artwork was generated with built-in imagegen using the supplied illustrated SpaceX icon as a composition reference. The bracelet, home, signal and wordmark are original Smartify content. The exact generation prompt is saved in `AppIcon-Prompt.txt` and in the PNG's `impeccable:prompt` tEXt metadata.

Paths below are relative to `apps/ios/Smartify`:

| File | Role |
|---|---|
| `Resources/Assets.xcassets/AppIcon.appiconset/image.png` | Finished 1024 × 1024 opaque RGB app icon |
| `Artwork/AppIcon-Prompt.txt` | Exact image-generation prompt |
| `Scripts/render_assets.cjs` | Regenerates `BraceletHero.imageset` from the bundled `Resources/Explorer/bracelet.js` model and preserves the app icon |

Run `node Scripts/render_assets.cjs` from `apps/ios/Smartify` to regenerate the bracelet hero. To replace the app icon, author a new image and replace `AppIcon.appiconset/image.png` directly. Keep the image a full 1024 × 1024 opaque RGB square; iOS applies the corner mask. Keep the bracelet, home and wordmark clear of the masked corners. Save the new exact prompt in both `AppIcon-Prompt.txt` and the PNG metadata.
