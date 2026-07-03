<div align="center">

<img src="screenshots/app-icon.png" width="128" alt="MangaDex Client icon">

# MangaDex Client

A native macOS app to search MangaDex, read chapters in-app, and batch-download
them as CBZ archives or image folders. Built with SwiftUI, targeting macOS 26's
Liquid Glass while running back to macOS 14.

</div>

![Browse](screenshots/browse.jpeg)

## Features

### Search and discovery

Title search with a cover grid, plus curated landing sections (latest,
recommended, recently added) with paging.

### Title detail

Cover, status, and description; filter chapters by language and scanlation
group; filter by status (all / downloaded / not downloaded / new); volume
grouping with NEW badges for unread releases; add or remove the title from your
library.

![Title detail](screenshots/manga-detail.jpeg)

### In-app reader

Single, double, vertical-scroll, and horizontal-scroll page modes; fit or
original sizing; right-to-left support; jump to page or chapter; keyboard and
tap navigation; next-chapter continuation. Reading position and per-title
reader settings are remembered for resume.

| Single page | Double page |
| --- | --- |
| ![Single page](screenshots/reader-single-page.jpeg) | ![Double page](screenshots/reader-double-page.jpeg) |
| **Vertical scroll** | **Horizontal scroll** |
| ![Vertical scroll](screenshots/reader-vertical-scroll.jpeg) | ![Horizontal scroll](screenshots/reader-horizontal-scroll.jpeg) |

### Library

Track read progress and re-scan the feed for newly released chapters, then
queue new chapters in one tap. Detail snapshots are cached for offline
browsing.

![Library](screenshots/library.jpeg)

### Downloads

Structured-concurrency download engine with configurable delay and overwrite
policy, writing CBZ (with ComicInfo.xml) and/or image folders. A priority rate
limiter keeps interactive requests responsive while staying within MangaDex's
at-home limits. The queue shows live progress with pause, resume, cancel, and
retry.

![Download queue](screenshots/downloader.jpeg)

### Settings

Download destination, inter-request delay, overwrite policy, output format,
content languages, and an NSFW content-rating toggle, plus reader defaults.

![Settings](screenshots/settings.jpeg)

## Requirements

macOS 14 or later to run. See [Development.md](DEVELOPMENT.md) to build from
source.

## Development

Build, test, and packaging instructions live in
[Development.md](DEVELOPMENT.md).
