# AGENTS

Multi-tool agent instructions for this project (single source of truth;
`CLAUDE.md` imports it via `@AGENTS.md`). Shared skills, agents, and commands
live in `.agents/` and are symlinked into each tool's directories on session
start by `.agents/hooks/agent-setup.sh` — edit items in `.agents/`, never the
symlinked copies.

## Project

MangaDex Downloader — a native macOS app (Swift + SwiftUI) in
`MangaDexDownloader/`, targeting the macOS 26 SDK with a macOS 14 floor.

## Workflows

1. Generate the Xcode project: `cd MangaDexDownloader && xcodegen generate`
2. Build and test: `xcodebuild -project MangaDexDownloader/MangaDexDownloader.xcodeproj -scheme MangaDexDownloader -destination 'platform=macOS' test`
3. Package a DMG: `MangaDexDownloader/scripts/build-dmg.sh`

## Guidelines & specs

- [Swift Guidelines](docs/swift-guidelines.md) — project generation (XcodeGen), build, test, and packaging details.
- Product spec: `.agents/PRPs/prds/swift-native-rewrite.prd.md`; phase plans in `.agents/PRPs/plans/`.
