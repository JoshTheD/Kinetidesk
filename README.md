# KinetiDesk

A cross-platform live wallpaper studio for **macOS, Windows, and Linux** inspired by **Wallpaper Engine** — native Swift/SwiftUI/AppKit on macOS, and Electron on Windows and Linux. Display animated GIFs and live interactive web pages behind your desktop icons, with real-time adjustments directly in the app's homepage.

## Easy Install (Recommended)

Go to the [Releases page](https://github.com/JoshTheD/Kinetidesk/releases/latest) and download the build for your operating system:

### macOS (Apple Silicon `arm64`, macOS 14+)
1. Download **`KinetiDesk-v1.3.6-macOS-arm64.zip`**.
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
1. Download **`KinetiDesk-v1.3.6-Windows-x64-Setup.exe`** (installer) or **`KinetiDesk-v1.3.6-Windows-x64.zip`** (portable).
2. Run the installer (if SmartScreen appears, click **More info → Run anyway**).
3. Launch **KinetiDesk** from the Start Menu or Desktop shortcut. It automatically attaches to the Windows desktop layer (`WorkerW`) behind your desktop icons and minimizes to the **system tray** when closed.

### Linux (`x64` — Arch, CachyOS, Fedora, openSUSE, Ubuntu/Debian & More)

#### One-Command Auto-Installer (Recommended)
Automatically detects your distro via `/etc/os-release` and installs the right native package (`.pacman`, `.rpm`, `.deb`, or portable `.tar.gz`):
```bash
curl -fsSL https://raw.githubusercontent.com/JoshTheD/Kinetidesk/main/scripts/install_linux.sh | bash
```

#### Arch Linux / CachyOS / EndeavourOS / Manjaro / Garuda
- **Native `.pacman` package (no FUSE required):**
  Download **`KinetiDesk-v1.3.6-Linux-x64.pacman`** and run:
  ```bash
  sudo pacman -U KinetiDesk-v1.3.6-Linux-x64.pacman
  ```
- **AUR-style `PKGBUILD` (build locally with `makepkg`):**
  ```bash
  cd desktop/packaging/arch
  makepkg -si
  ```

#### Fedora / Nobara / Bazzite / openSUSE (`.rpm`)
Download **`KinetiDesk-v1.3.6-Linux-x86_64.rpm`** and run:
```bash
# Fedora / Nobara
sudo dnf install ./KinetiDesk-v1.3.6-Linux-x86_64.rpm

# openSUSE
sudo zypper install --allow-unsigned-rpm ./KinetiDesk-v1.3.6-Linux-x86_64.rpm
```

#### Ubuntu / Debian / Linux Mint / Pop!_OS (`.deb`)
Download **`KinetiDesk-v1.3.6-Linux-amd64.deb`** and run:
```bash
sudo apt install ./KinetiDesk-v1.3.6-Linux-amd64.deb
```

#### Universal (`AppImage` / portable `tar.gz`)
- **AppImage:**
  ```bash
  chmod +x KinetiDesk-v1.3.6-Linux-x86_64.AppImage
  ./KinetiDesk-v1.3.6-Linux-x86_64.AppImage
  ```
  *(On Arch/CachyOS without `fuse2`: install `fuse2` or run with `--appimage-extract-and-run`.)*
- **Portable `.tar.gz` (NixOS, Void, Gentoo, Alpine, etc.):**
  Extract `KinetiDesk-v1.3.6-Linux-x64.tar.gz` and run `./kinetidesk-desktop`.

#### Wayland & X11 Compositor Notes
- **X11 (XFCE, Cinnamon, MATE, i3, Plasma X11):** Uses native X11 `desktop` window layering behind icons automatically.
- **Wayland (CachyOS / KDE Plasma 6, GNOME, Hyprland, Sway):** KinetiDesk auto-enables Ozone Wayland (`--ozone-platform-hint=auto`) and displays your detected distro & session in **Settings**. Because Wayland isolates desktop layers per compositor:
  - **Hyprland:** Add a window rule matching `class:^(KinetiDesk)$` if you want the studio tiled/floating on a specific workspace.
  - **KDE Plasma 6 / GNOME / CachyOS:** Use **System Settings → Window Rules** (or an X11 session for true behind-icons desktop attachment).
- KinetiDesk keeps running in the **system tray** when closed (install `libappindicator-gtk3` on minimal Arch/CachyOS setups if the tray icon doesn't appear).

> **Pick a preset or create your own!** All platforms include the same 6 built-in presets, the **GIF Design Studio**, and the shared **Community Hub** synced across macOS, Windows, and Linux users.

---

## Features

- **Animated GIF Wallpapers** — Smooth `ImageIO` / `CALayer` playback on macOS (and native rendering on Windows/Linux) with adjustable speed (`0.1×`–`3.0×`), fit mode (`Fill`, `Fit`, `Stretch`, `Center`), zoom, X/Y offset, flip H/V, and backdrop color.
- **Live Website & HTML5 Wallpapers** — `WKWebView` (macOS) and Chromium `<webview>` (Windows/Linux) engine supporting remote URLs, dashboards, WebGL shaders, and local `.html` files with:
  - Interactive Desktop Mode (toggle click-through vs. clickable desktop)
  - Page zoom, X/Y scroll & shift controls
  - Hide scrollbars, mute page audio, mobile user-agent toggle
  - Auto-refresh interval (`30s`–`1h`)
  - Live custom CSS & JavaScript injection
- **Visual Grading** — Real-time Brightness, Contrast, Saturation, Hue Shift, Blur, Opacity, Vignette, and Color Tint overlay synced live between preview and desktop.
- **10 Built-in Themes & Custom Color Palettes** — Switch live between Obsidian, all 4 Catppuccin flavors (*Mocha*, *Macchiato*, *Frappé*, *Latte*), *Gruvbox Dark*, *Nord*, *Tokyo Night*, *Dracula*, and *Rosé Pine*, or upload your own JSON color palette. Pre-designed wallpaper backgrounds and thumbnails automatically adapt to your active palette across macOS, Windows, and Linux.
- **Customizable Sidebar Quick Widgets** — Personalize the bottom-left quick dock (Play/Pause, Mute, Refresh Rate/FPS, Next Wallpaper, Cycle Theme, Sync Presets, Playlist Cycle, Power, Check Updates, and Pause on Fullscreen on macOS). The **Settings** button stays pinned on the right, the FPS toggle is off by default, and your widget layout persists across updates.
- **Wallpaper Engine–Inspired Studio UI** — 3-pane layout with library sidebar, hero active strip, searchable/sortable 16:10 gallery grid, drag-and-drop import (`.gif` / `.html`), and collapsible right-hand inspector.
- **Multi-Display & Smart Playback** — Mirror or assign independent wallpapers per monitor, auto-pause on fullscreen apps (macOS) / Low Power Mode (macOS) / battery, playlist auto-rotation with shuffle, and a Menu Bar Extra (macOS) / System Tray icon (Windows & Linux).
- **GIF Design Studio** — Turn any single image or image sequence into a looping animated GIF wallpaper with 7 built-in effects (*Ken Burns Drift*, *Breathing Pulse*, *Float Drift*, *Color Shimmer*, *Floating Bokeh*, *Soft Rain*, and *Cross-Fade Loop*), custom resolution/FPS/duration, color grading, and one-click export.
- **Shared Community Hub** — Syncs across all macOS, Windows, and Linux users via [`community/catalog.json`](community/catalog.json) with search, tag filters, cached thumbnails, and one-click **Install & Apply**. Submit creations via a pre-filled GitHub Issue (auto-synced by [`.github/workflows/community-sync.yml`](.github/workflows/community-sync.yml) once approved) or direct GitHub API publish.
- **Automatic Updates** — Checks GitHub Releases automatically and downloads new builds (`KinetiDesk.app` auto-installer on macOS; release notifications and installer links on Windows/Linux).
- **Performance Mode (`15 / 30 / 60 FPS`)** — Defaults to **Balanced (30 FPS)** with true `requestAnimationFrame` pausing, cached gallery thumbnails, and automatic sleep/battery/fullscreen pause.
- **6 Built-in Presets** — Ready out of the box offline:
  - Web: *Aurora Drift*, *Neon Synth Grid*, *Minimal Glass Clock*, *Rainy Lo-Fi Window*
  - GIF: *Prism Wave*, *Starfall Bokeh*

---

## Build from Source

### Build macOS App Locally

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

## Keyboard Shortcuts & Tray Controls

### macOS Global Shortcuts
- `⌘⇧P` — Pause / Resume wallpaper
- `⌘⇧N` — Next wallpaper
- `⌘⇧M` — Mute / Unmute audio

### Windows & Linux
- Use the **System Tray** icon menu to open Studio, pause/resume, skip to the next wallpaper, mute/unmute, or quit.

## Uninstall & Data Location

Imported GIFs, HTML pages, library metadata, custom color palettes, and widget settings are stored in:

- **macOS:** `~/Library/Application Support/KinetiDesk/`
  - Quit KinetiDesk from the menu bar, drag `KinetiDesk.app` to the Trash, and optionally delete the folder above.
- **Windows:** `%APPDATA%\kinetidesk-desktop\`
  - Quit KinetiDesk from the system tray, uninstall via **Settings → Apps** (or delete the portable folder), and optionally delete the data folder above.
- **Linux:** `~/.config/kinetidesk-desktop/`
  - Quit KinetiDesk from the system tray, delete the AppImage or run `sudo apt remove kinetidesk-desktop`, and optionally delete the data folder above.
