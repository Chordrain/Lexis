<p align="center">
  <img src="assets/icon.png" width="108" height="108" alt="Lexis App Icon">
</p>

<h1 align="center">Lexis</h1>

<p align="center">
  A minimal, monochrome personal vocabulary notebook for macOS.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-111111?style=flat-square" alt="macOS 14+">
  <img src="https://img.shields.io/badge/swift-6.0-333333?style=flat-square" alt="Swift 6.0">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-555555?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  English · <a href="README_CN.md">简体中文</a>
</p>

<p align="center">
  <img src="assets/screenshot.png" width="880" alt="Lexis Screenshot">
</p>

## Overview

**Lexis** is a native macOS app for building and revisiting your own dictionary of words, etymologies, and usage notes. Inspired by Apple's built-in Dictionary, it strips away color accents, formatting toolbars, and visual clutter so your notes stay front and center.

## Features

- **Monochrome Frosted-Glass UI** — Translucent grayscale interface by default, with a one-key toggle to solid opaque mode (`⇧⌘T`).
- **Seamless Reading & Editing** — Switch between rendered notes and plain-text editing (`⌘E`) with zero layout jump.
- **Focused Markdown** — Supports `#` / `##` headings, `**bold**`, `*italic*`, `++underline++` (or `<u>`), bullet/numbered lists, and `[links](url)`. Everything else stays untouched as literal text.
- **Instant Search** — Real-time filtering ranked by exact match, prefix match, and substring match (`⌘F`).
- **Keyboard-First Navigation** — Add words from a lightweight popover (`⌘N`), browse history (`⌘[` / `⌘]`), and adjust font size on the fly (`⌘+` / `⌘-`).
- **100% Native & Offline** — Built with SwiftUI and SwiftData with zero third-party dependencies and no network requests. Includes **Graphite** and **Porcelain** app icons in Settings (`⌘,`).

## Keyboard Shortcuts

| Action | Shortcut |
| :--- | :--- |
| New Word | `⌘N` |
| Toggle Edit / Done | `⌘E` |
| Search | `⌘F` |
| Back / Forward in History | `⌘[` / `⌘]` |
| Previous / Next Word | `↑` / `↓` |
| Increase / Decrease Text Size | `⌘+` / `⌘-` |
| Toggle Translucent Window | `⇧⌘T` |
| Settings (App Icon) | `⌘,` |

## Installation

### Download

Download the latest release from [Releases](https://github.com/Chordrain/Lexis/releases), move **Lexis.app** to `/Applications`, and launch it.

### Build from Source

Requires **macOS 14.0 (Sonoma)** or later and **Xcode 16.0** or later.

```bash
git clone https://github.com/Chordrain/Lexis.git
cd Lexis
open MyDictionary.xcodeproj
```

Or build directly from the command line:

```bash
xcodebuild -project MyDictionary.xcodeproj -scheme MyDictionary -configuration Release build
```

## License

Released under the [MIT License](LICENSE).
