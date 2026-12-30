# DriftWall

A native macOS live wallpaper studio inspired by **Wallpaper Engine**. Display animated GIFs and live interactive web pages behind your desktop icons, with real-time adjustments directly in the app's homepage.

## Easy Install (Recommended)

1. **Download the latest release**
   - Go to the [Releases page](https://github.com/JoshTheD/driftwall/releases/latest).
   - Under **Assets**, click **`DriftWall-v1.1.2-macOS-arm64.zip`** to download it.
2. **Unzip the archive**
   - Open your `Downloads` folder and double-click `DriftWall-v1.1.2-macOS-arm64.zip`.
   - This extracts **`DriftWall.app`**.
3. **Move to Applications**
   - Drag **`DriftWall.app`** into your **`Applications`** folder (optional, but recommended so it stays organized and easy to find in Spotlight).
4. **Open DriftWall (First Launch)**
   - Because DriftWall is an independent open-source app signed ad-hoc (not Apple-notarized), macOS Gatekeeper may show a warning on first launch.
   - **Option A (macOS UI):** Open **Applications**, **right-click** (or Control-click) **`DriftWall.app`**, click **Open**, and click **Open** again in the dialog. (On macOS 15+, if blocked, go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.)
   - **Option B (Terminal):** Clear the download quarantine flag and launch:
     ```bash
     xattr -cr /Applications/DriftWall.app
     open /Applications/DriftWall.app
     ```
5. **Start customizing!**
   - Pick one of the 6 built-in presets right from the homepage, or click **Add Wallpaper** to import a `.gif` file, download a GIF from a URL, add any live website, or drop `.gif` / `.html` files directly onto the window.
   - Closing the studio window keeps your wallpaper running in the **menu bar** (sparkles TV icon).

> **System Requirements:** macOS 14.0 (Sonoma) or newer on Apple Silicon (`arm64`: M1, M2, M3, M4+). Intel Macs can build from source below.

---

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
- **GIF Design Studio** — Turn any single image or image sequence into a looping animated GIF wallpaper with 7 built-in effects (*Ken Burns Drift*, *Breathing Pulse*, *Float Drift*, *Color Shimmer*, *Floating Bokeh*, *Soft Rain*, and *Cross-Fade Loop*), custom resolution/FPS/duration, color grading, and one-click export.
- **Shared Community Hub** — Syncs across all DriftWall users via [`community/catalog.json`](community/catalog.json) with search, tag filters, cached thumbnails, and one-click **Install & Apply**. Submit creations via a pre-filled GitHub Issue (auto-synced by [`.github/workflows/community-sync.yml`](.github/workflows/community-sync.yml) once approved) or direct GitHub API publish.
- **Automatic Updates** — Checks GitHub Releases automatically on launch and every 6 hours, verifies downloaded app signatures, safely swaps `DriftWall.app`, and relaunches.
- **Performance Mode (`15 / 30 / 60 FPS`)** — Defaults to **Balanced (30 FPS)** with true `requestAnimationFrame` pausing, cached gallery thumbnails, and automatic sleep/fullscreen pause.
- **6 Built-in Presets** — Ready out of the box offline:
  - Web: *Aurora Drift*, *Neon Synth Grid*, *Minimal Glass Clock*, *Rainy Lo-Fi Window*
  - GIF: *Prism Wave*, *Starfall Bokeh*

---

## Build from Source

Requires macOS 14.0+ and Xcode (or Xcode Command Line Tools).

```bash
# 1. Clone the repository
git clone https://github.com/JoshTheD/driftwall.git
cd driftwall

# 2. Build and sign DriftWall.app
chmod +x build_app.sh
./build_app.sh

# 3. Launch the app
open DriftWall.app
```

*(Building on an Intel Mac? Change `-target arm64-apple-macosx14.0` to `-target x86_64-apple-macosx14.0` in `build_app.sh`.)*

### Run Automated Tests

```bash
./tests/run_tests.sh
```

### Regenerate Built-in GIF Presets & App Icon

```bash
swift scripts/generate_assets.swift "$(pwd)"
```

---

## Keyboard Shortcuts

- `⌘⇧P` — Pause / Resume wallpaper
- `⌘⇧N` — Next wallpaper
- `⌘⇧M` — Mute / Unmute audio

## Uninstall & Data Location

- Imported GIFs, HTML pages, library metadata, and settings are stored in:
  `~/Library/Application Support/DriftWall/`
- To uninstall, quit DriftWall from the menu bar, drag `DriftWall.app` to the Trash, and optionally remove the Application Support folder above.
