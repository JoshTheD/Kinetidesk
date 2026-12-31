# KinetiDesk

A native macOS live wallpaper studio inspired by **Wallpaper Engine**. Display animated GIFs and live interactive web pages behind your desktop icons, with real-time adjustments directly in the app's homepage.

## Easy Install (Recommended)

Go to the [Releases page](https://github.com/JoshTheD/Kinetidesk/releases/latest) and download the build for your operating system:

### macOS (Apple Silicon `arm64`, macOS 14+)
1. Download **`KinetiDesk-v1.2.2-macOS-arm64.zip`**.
2. Double-click the zip in `Downloads` to extract **`KinetiDesk.app`**.
3. Drag **`KinetiDesk.app`** into **`Applications`**.
4. First launch (ad-hoc signed, not Apple-notarized):
   - **Option A (UI):** Right-click **`KinetiDesk.app`** → **Open** → **Open** (or **System Settings → Privacy & Security → Open Anyway**).
   - **Option B (Terminal):**
     ```bash
     xattr -cr /Applications/KinetiDesk.app
     open /Applications/KinetiDesk.app
     ```
5. Closing the studio window keeps your wallpaper running in the **menu bar**; clicking the Dock icon reopens it.

### Windows (`x64`, Windows 10/11)
1. Download **`KinetiDesk-v1.2.2-Windows-x64-Setup.exe`** (installer) or **`KinetiDesk-v1.2.2-Windows-x64.zip`** (portable).
2. Run the installer (if SmartScreen appears, click **More info → Run anyway**).
3. Launch **KinetiDesk** from the Start Menu or Desktop shortcut. It automatically attaches to the Windows desktop layer (`WorkerW`) behind your desktop icons and minimizes to the **system tray** when closed.

### Linux (`x64`, X11 / Desktop environments)
1. Download **`KinetiDesk-v1.2.2-Linux-x86_64.AppImage`** (universal) or **`KinetiDesk-v1.2.2-Linux-amd64.deb`** (Ubuntu/Debian).
2. **AppImage:**
   ```bash
   chmod +x KinetiDesk-v1.2.2-Linux-x86_64.AppImage
   ./KinetiDesk-v1.2.2-Linux-x86_64.AppImage
   ```
   **Debian/Ubuntu (`.deb`):**
   ```bash
   sudo dpkg -i KinetiDesk-v1.2.2-Linux-amd64.deb
   kinetidesk-desktop
   ```
3. KinetiDesk uses the native X11 `desktop` window layer and keeps running in the **system tray** when closed.

> **Pick a preset or create your own!** All platforms include the same 6 built-in presets, the **GIF Design Studio**, and the shared **Community Hub** synced across macOS, Windows, and Linux users.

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
- **Shared Community Hub** — Syncs across all KinetiDesk users via [`community/catalog.json`](community/catalog.json) with search, tag filters, cached thumbnails, and one-click **Install & Apply**. Submit creations via a pre-filled GitHub Issue (auto-synced by [`.github/workflows/community-sync.yml`](.github/workflows/community-sync.yml) once approved) or direct GitHub API publish.
- **Automatic Updates** — Checks GitHub Releases automatically on launch and every 6 hours, verifies downloaded app signatures, safely swaps `KinetiDesk.app`, and relaunches.
- **Performance Mode (`15 / 30 / 60 FPS`)** — Defaults to **Balanced (30 FPS)** with true `requestAnimationFrame` pausing, cached gallery thumbnails, and automatic sleep/fullscreen pause.
- **6 Built-in Presets** — Ready out of the box offline:
  - Web: *Aurora Drift*, *Neon Synth Grid*, *Minimal Glass Clock*, *Rainy Lo-Fi Window*
  - GIF: *Prism Wave*, *Starfall Bokeh*

---

## Build from Source

Requires macOS 14.0+ and Xcode (or Xcode Command Line Tools).

```bash
# 1. Clone the repository
git clone https://github.com/JoshTheD/Kinetidesk.git
cd Kinetidesk

# 2. Build and sign KinetiDesk.app
chmod +x build_app.sh
./build_app.sh

# 3. Launch the app
open KinetiDesk.app
```

*(Building on an Intel Mac? Change `-target arm64-apple-macosx14.0` to `-target x86_64-apple-macosx14.0` in `build_app.sh`.)*

### Build Windows / Linux App Locally

Requires Node.js 20+:

```bash
cd desktop
npm install
npm start          # Run locally in dev mode
npm run build:win  # Build Windows .exe + .zip (on Windows)
npm run build:linux # Build Linux .AppImage + .deb (on Linux)
```

GitHub Actions (`.github/workflows/build-desktop.yml`) automatically builds and attaches both Windows and Linux packages whenever a `v*` tag is pushed.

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
  `~/Library/Application Support/KinetiDesk/`
- To uninstall, quit KinetiDesk from the menu bar, drag `KinetiDesk.app` to the Trash, and optionally remove the Application Support folder above.
