# Approved theme palettes — 2026-12-07

The six approved presets ship in the ordinary app in Debug and Release. `--palette-preview` is obsolete. Liquid Glass has its own [rollout record](LIQUID_GLASS_DEFAULT_20261207.md). The preset IDs, light/dark assignments, and custom primary/accent values are kept; no data migration is needed. Kayısı Kremi is the default for the existing `film_negative` slot.

| Former preset name | Approved preset (TR / EN) | Canvas | Main accent |
|---|---|---|---|
| Negatif | Kayısı Kremi / Apricot Cream | `#FCF2E8` | `#994329` |
| Kâğıt | Lavanta Sisi / Lavender Mist | `#F7F0F8` | `#694584` |
| Sahil | Nane Yaprağı / Mint Leaf | `#EFF7F1` | `#205C4E` |
| Grafit | Gece İrisi / Night Iris | `#242136` | `#D2C0F0` |
| Karanlık Oda | Gül Kurusu / Dusty Rose | `#2D2027` | `#F4B69A` |
| Fiyort | Yeşil Çay / Green Tea | `#172D2A` | `#CEDDA5` |

Source direction: the attached references’ warm editorial pastels, petrol/teal backgrounds, and soft blue/lavender accents. Softer surfaces group content; the dominant accent identifies actions. Project thumbnails are not recolored: photo-less covers take on soft tones from the active palette, and the streak count is kept with a quiet outline. The existing outro follows the current theme on new renders; saved videos are not changed.

Theme tests check a 4.5:1 contrast ratio for the tested text and fill pairs on the canvas, cards, and photo-less covers. This does not measure every possible glass backdrop, tinted photo badge, or system list style.

Verified on the iPhone 14 / iOS 26.5 simulator: 11 theme tests and 2 UI tests passed with neither preview argument. The tests opened all six themes on Home, verified their names in Appearance, switched to Lavanta Sisi, and opened a populated project and Studio in light and dark themes. Three additional tests for the exported outro and localized copy passed. The unsigned generic iOS Release build passed; its resources contained all six names in the 19 non-Turkish language bundles, with Turkish as the source. No hardware or App Store submission was performed.

[Six active presets](../test_outputs/preset-themes-20261207/six-palettes.png) · [Project detail before/after and Studio](../test_outputs/preset-themes-20261207/project-and-studio.png) · [Preset tests](../test_outputs/preset-themes-20261207/presets.xcresult) · [Outro tests](../test_outputs/preset-themes-20261207/outro.xcresult) · [Release build log](../test_outputs/preset-themes-20261207/release.log)

[Historical opt-in design comparison](../test_outputs/palette-preview-20261207/detail-comparison.png). The historical “before” screenshot in the new comparison used the experimental Glass flag, whereas the three new captures use the normal app.
