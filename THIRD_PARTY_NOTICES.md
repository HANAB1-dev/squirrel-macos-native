# Third-Party Notices & GPL-3.0 Modification Statement

## 1. GPL-3.0 Modification Notice (Section 5(a))

This project (**Squirrel macOS Native**, version `0.1.0`) distributes source patches and build scripts derived from **Squirrel (鼠鬚管) 1.1.2** (`rime/squirrel`, commit `876adebaf2f612951dcdca8a591de65401222b9a`).

- **Original Project**: [rime/squirrel](https://github.com/rime/squirrel) — Copyright © Rime Developers / Leo Liu and contributors.
- **License**: GNU General Public License v3.0 ([LICENSE](LICENSE)).
- **Modification Dates**: `2026-12-30`, `2026-12-31`, `2027-01-01`.
- **Summary of Modifications** (contained in `patches/NativeCapsule.patch`):
  - `sources/SquirrelView.swift`: Added `CapsuleRow` width-based candidate grouping, original selection labels, multiline capsule drawing, hit-testing and layout fallback.
  - `sources/SquirrelTheme.swift`: Added `native_capsule`, `native_translucency`, `follow_system_accent` theme switches and `CapsuleStyle` with `NSColor.controlAccentColor` & translucent palette support.
  - `sources/SquirrelPanel.swift`: Enabled capsule mode `NSVisualEffectView` (`.popover`), mouse tracking area, and `event.locationInWindow` coordinate conversion. Exposed the visible group to the input controller.
  - `sources/SquirrelInputController.swift` and `sources/CapsulePaging.swift` coordinate keyboard and scroll navigation across groups and engine pages using the active schema.
  - `sources/CapsuleKeys.cc` and `sources/Squirrel-Bridging-Header.h` expose librime key and modifier name lookups to Swift.
  - `sources/SquirrelConfig.swift`: Added schema list and map access for key bindings and `"accent"` color keyword parsing (`NSColor.controlAccentColor`).
  - `sources/SquirrelApplicationDelegate.swift` & `resources/Info.plist`: Suppressed duplicate `ascii_mode` notifications. Disabled Sparkle automatic update checks (`SUEnableAutomaticChecks = false`, no updater instance) and added template icon metadata (`TISIconIsTemplate`, `TISIconLabels`).
  - `sources/UpstreamRelease.swift`: Added an on-demand upstream release metadata check. No automatic download or installation.

## 2. Corresponding Source for Binary Releases

Whenever prebuilt binaries (such as `Squirrel-Native-v0.1.0-arm64.zip` or `CapsulePreview-v0.1.0-arm64.zip`) are distributed on GitHub Releases:

- The frontend build uses upstream `rime/squirrel` tag `1.1.2` (`876adebaf2f612951dcdca8a591de65401222b9a`) and its submodules (`librime`, `Sparkle`), together with the exact matching git tag of this repository (`patches/NativeCapsule.patch`, `icons/*.m`, `icons/Zhong.h`, `preview/*`, `scripts/*`).
- Both bundles carry this notice, GPL-3.0 as `LICENSE.txt`, and the same `licenses/` directory under `Contents/Resources`. The preview only embeds librime, not the full set of plugins and data. The shared directory includes notices for both distributions.
- For binary distribution, make the matching frontend sources, build scripts and relevant upstream sources available with the release. Use the release build report and the source links in [licenses/SOURCES.txt](licenses/SOURCES.txt) to identify revisions. The upstream macOS [librime 1.16.0 release](https://github.com/rime/librime/releases/tag/1.16.0) supplies the plugin revisions in `version-info.txt`.

## 3. Upstream & Third-Party Components

| Component | Upstream Repository | Baseline Version / Commit | License |
| --- | --- | --- | --- |
| Squirrel (鼠鬚管) | https://github.com/rime/squirrel | `1.1.2` (`876adebaf2f612951dcdca8a591de65401222b9a`) | GPL-3.0 |
| librime | https://github.com/rime/librime | `a251145d3aafa33871824a40bbec04c966bd8b56` | BSD-3-Clause |
| Sparkle | https://github.com/sparkle-project/Sparkle | `41847a58cdef7506b257591fcca6f9495df591d4` | MIT |
| plum (referenced in upstream) | https://github.com/rime/plum | `4c28f11f451facef809b380502874a48ba964ddb` | LGPL-3.0 |
| librime-lua | https://github.com/hchunhui/librime-lua | `68f9c36` | BSD-3-Clause |
| librime-octagram | https://github.com/lotem/librime-octagram | `dfcc151` | BSD-3-Clause |
| librime-predict | https://github.com/rime/librime-predict | `920bd41` | BSD-3-Clause |
| Lua | https://www.lua.org/ | 5.4.6 | MIT |
| OpenCC and conversion data | https://github.com/BYVoid/OpenCC | `556ed22` | Apache-2.0 |

The shared data includes Rime bopomofo, cangjie, essay, luna-pinyin, prelude, stroke, terra-pinyin and the traditional Chinese octagram models. Their LGPL-3.0 notices are provided individually. Data snapshots were matched by comparing file contents with the official 1.1.2 package. Preserve embedded attributions, including the [CC-CEDICT](https://cc-cedict.org/wiki/) reference published by MDBG under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) in `terra_pinyin.dict.yaml`.

The license directory also includes notices for glog, LevelDB, marisa-trie, yaml-cpp, RapidJSON, Darts-clone and Boost. See [licenses/SHA256SUMS](licenses/SHA256SUMS) for checksums. Individual upstream licenses apply to their respective components.

## 4. Menu and Cursor Icons

The two “中” template icons are project artwork distributed under the same GPL-3.0 terms as this project. The shared drawing code in `icons/Zhong.h` combines five rounded rectangles using Core Graphics. It does not read a font, extract glyph outlines or embed font data.

- `icons/MenuIcon.m` draws a rounded badge with a transparent center mark. It supplies `rime.pdf` in both apps and the menu templates in the input method.
- `icons/Plain.m` draws the standalone mark for `zh_HK.lproj/SquirrelMode.pdf`. The operating system supplies the cursor indicator background.

These statements cover the two custom templates. Candidate text continues to use the local macOS text rendering system at runtime.
