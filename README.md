# MangaDex Client

A native macOS app to search MangaDex, filter chapters by language and
scanlation group, and batch-download them as CBZ archives or image folders.
Built with SwiftUI, targeting macOS 26's Liquid Glass while running back to
macOS 14.

Features: title search with a cover grid, title detail with language +
scanlation-group filters and chapter multi-select, a structured-concurrency
download engine (configurable max concurrent downloads / delay / overwrite
policy, CBZ + ComicInfo.xml and/or image folders), a live download queue
(pause / resume / cancel / retry), and a library that remembers downloaded
titles and re-scans the feed for newly released chapters.

> Status: native rewrite in progress on `feat/swift-native-rewrite`. See
> `.agents/PRPs/prds/swift-native-rewrite.prd.md` for the product spec and
> `.agents/PRPs/plans/` for phase plans.

## Requirements

- macOS 14 or later to run.
- Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build
  (`brew install xcodegen`). The app is compiled against the macOS 26 SDK and
  adopts Liquid Glass there, with a `.regularMaterial` fallback on macOS 14/15.

## Build and run

```bash
cd MangaDexClient
xcodegen generate
open MangaDexClient.xcodeproj   # then run from Xcode
```

Or build and launch from the command line:

```bash
cd MangaDexClient
xcodegen generate
xcodebuild -project MangaDexClient.xcodeproj -scheme MangaDexClient build
open "$(xcodebuild -project MangaDexClient.xcodeproj -scheme MangaDexClient -showBuildSettings | awk -F' = ' '/ BUILT_PRODUCTS_DIR/{print $2}')/MangaDexClient.app"
```

The generated `.xcodeproj` is not committed; `project.yml` is the source of
truth. Re-run `xcodegen generate` after adding or removing files.

## Test

```bash
cd MangaDexClient
xcodebuild -project MangaDexClient.xcodeproj -scheme MangaDexClient -destination 'platform=macOS' test
```

## Package a DMG

```bash
cd MangaDexClient
./scripts/build-dmg.sh
```

Output lands in `MangaDexClient/dist/`. Builds are ad-hoc signed
(unsigned for distribution); see [SIGNING.md](SIGNING.md) for the one-time
Gatekeeper step and the Developer ID plan. CI
(`.github/workflows/macos.yml`) builds and tests on every push/PR and attaches
a DMG to the GitHub Release on a `v*` tag.

## Project layout

```
MangaDexClient/
  project.yml            XcodeGen spec (source of truth)
  Info.plist             bundle metadata
  Sources/
    App/                 app entry, NavigationSplitView shell, AppModel
    API/                 MangaDex client, models, rate limiter (Phase 2)
    Core/                download engine, writers, CBZ zip, naming (Phases 4-5)
    Features/            search, queue, library, settings (Phases 3, 6-8)
    UI/                  glass helper, flow layout
  Tests/                 Swift Testing suite
  scripts/build-dmg.sh   DMG packaging (Phase 9)
```

The previous PySide6/Qt implementation remains under `src/` as a behavioral
reference during the port and will be removed once parity is verified.
