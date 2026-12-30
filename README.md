# DriftWall

A native macOS live wallpaper studio inspired by **Wallpaper Engine**. Display animated GIFs and live interactive web pages behind your desktop icons, with real-time adjustments directly in the app's homepage.

## Features

- **Animated GIF Wallpapers** — Smooth `ImageIO` / `CALayer` playback with adjustable speed (`0.1×`–`3.0×`), fit mode (`Fill`, `Fit`, `Stretch`, `Center`), zoom, X/Y offset, flip H/V, and backdrop color.
- **Live Website & HTML5 Wallpapers** — `WKWebView` engine supporting remote URLs, dashboards, WebGL shaders, and local `.html` files with:
  - Interactive Desktop Mode (toggle click-through vs. clickable desktop)
  - Page zoom, X/Y scroll & shift controls
  - Hide scrollbars, mute page audio, mobile user-agent toggle
  - Auto-refresh interval (`30s`–`1h`)
  - Live custom CSS & JavaScript injection
- **Visual Grading** — Real-time Brightness, Contrast, Saturation, Hue Shift, Blur, Opacity, Vignette, and Color Tint overlay synced live between preview and desktop.
- **Wallpaper Engine–Inspired Studio UI** — Dark 3-pane layout with library sidebar, hero active strip, searchable/sortable 16:10 gallery grid, drag-and-drop import (`.gif` / `.html`), and collapsible right-hand inspector.
- **Multi-Display & Smart Playback** — Mirror or assign independent wallpapers per monitor, auto-pause on fullscreen apps / Low Power Mode / battery, playlist auto-rotation with shuffle, and a Menu Bar Extra.
- **6 Built-in Presets** — Ready out of the box offline:
  - Web: *Aurora Drift*, *Neon Synth Grid*, *Minimal Glass Clock*, *Rainy Lo-Fi Window*
  - GIF: *Prism Wave*, *Starfall Bokeh*

## Requirements

- macOS 14.0+ (Apple Silicon `arm64` build script configured; Intel works by adjusting `-target`)
- Xcode Command Line Tools or Xcode

## Build & Run

```bash
chmod +x build_app.sh scripts/generate_assets.swift
./build_app.sh
open DriftWall.app
```

To regenerate the bundled GIF presets and `AppIcon.icns`:

```bash
swift scripts/generate_assets.swift "$(pwd)"
```

## Keyboard Shortcuts

- `⌘⇧P` — Pause / Resume wallpaper
- `⌘⇧N` — Next wallpaper
- `⌘⇧M` — Mute / Unmute audio

## Storage

Imported GIFs, HTML pages, library metadata, and settings are stored in:
`~/Library/Application Support/DriftWall/`
