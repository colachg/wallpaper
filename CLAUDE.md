# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

macOS menu bar app that fetches and sets Bing daily wallpapers. Pure Swift, no external dependencies — uses only Apple frameworks (SwiftUI, AppKit, ServiceManagement, Foundation).

Requires Swift 6.4+ (Xcode 27) and macOS 15+.

## Build & Run Commands

```sh
just dev       # Debug build + run executable directly (fast iteration)
just run       # Release build → create .app bundle → open in Finder
just build     # Release build only
just bundle    # Build + create signed .app bundle in build/
just install   # Install to /Applications/Wallpaper.app
just test      # Run tests (Swift Testing framework)
just clean     # Remove .build/ and build/ directories
```

## Architecture

Four-file MVVM structure:

- **WallpaperApp.swift** — `@main` SwiftUI app entry point. Menu bar window UI with image preview card, navigation arrows, and toolbar (refresh, launch-at-login, update, quit).
- **WallpaperManager.swift** — `@MainActor @Observable` view model. Handles Bing API fetching (last 10 days via two paginated calls), UHD image downloading, file-based caching (`~/Library/Caches/BingWallpaper/`), wallpaper application to all screens, and hourly refresh timer.
- **UpdateChecker.swift** — `@MainActor @Observable` auto-update checker. Polls GitHub releases daily, downloads zip, extracts, swaps app bundle in-place, and relaunches. Falls back to opening browser on failure.
- **BingAPI.swift** — Codable models (`BingResponse`, `BingImage`) and `WallpaperError` enum.

API endpoint: `https://www.bing.com/HPImageArchive.aspx?format=js&idx={idx}&n={count}&mkt={locale}`

## Bundle Configuration

- Bundle ID: `com.colachg.Wallpaper`
- `LSUIElement: true` (menu bar only, no dock icon)
- Info.plist lives in `Resources/` and is copied into the bundle by `just bundle`

## Active Technologies
- Swift 6.2+ (strict concurrency mode) + SwiftUI, AppKit (Apple frameworks only) (002-refactor-favorites-ux)
- File-based — JSON preferences, cached JPEG images (002-refactor-favorites-ux)
- Swift 6.2+ (strict concurrency) + SwiftUI, AppKit, Foundation (003-fix-dislike-behavior)
- File-based (JSON preferences, cached JPEGs) (003-fix-dislike-behavior)
- File-based — JSON preferences at `~/Library/Application Support/BingWallpaper/preferences.json` (004-sort-favorites-by-date)

## Recent Changes
- 002-refactor-favorites-ux: Added Swift 6.2+ (strict concurrency mode) + SwiftUI, AppKit (Apple frameworks only)
