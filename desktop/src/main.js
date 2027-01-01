const { app, BrowserWindow, ipcMain, dialog, screen, Tray, Menu, shell, powerMonitor, nativeImage, nativeTheme } = require('electron');
const path = require('path');
const { pathToFileURL } = require('url');
const fs = require('fs');
const crypto = require('crypto');
const { execFile } = require('child_process');
const https = require('https');
const http = require('http');

const REPO_OWNER = 'JoshTheD';
const REPO_NAME = 'Kinetidesk';
const DEFAULT_COMMUNITY_URL = `https://raw.githubusercontent.com/${REPO_OWNER}/${REPO_NAME}/main/community/catalog.json`;
const ALL_DISPLAYS_KEY = 'ALL';

function detectLinuxEnvironment() {
  if (process.platform !== 'linux') return null;
  let id = 'linux', idLike = '', prettyName = 'Linux';
  try {
    const raw = fs.readFileSync('/etc/os-release', 'utf8');
    const get = (key) => {
      const m = raw.match(new RegExp(`^${key}=["']?([^"'\\n]+)["']?$`, 'm'));
      return m ? m[1] : '';
    };
    id = get('ID') || id;
    idLike = get('ID_LIKE') || '';
    prettyName = get('PRETTY_NAME') || id;
  } catch {}
  const sessionType = (process.env.XDG_SESSION_TYPE || (process.env.WAYLAND_DISPLAY ? 'wayland' : 'x11')).toLowerCase();
  const isWayland = sessionType === 'wayland' || Boolean(process.env.WAYLAND_DISPLAY);
  const desktop = process.env.HYPRLAND_INSTANCE_SIGNATURE ? 'Hyprland'
    : process.env.SWAYSOCK ? 'Sway'
    : (process.env.XDG_CURRENT_DESKTOP || process.env.DESKTOP_SESSION || 'Desktop');
  const isArchFamily = /\b(arch|cachyos|endeavouros|manjaro|garuda|steamos|artix)\b/i.test(`${id} ${idLike}`);
  return { id, idLike, prettyName, sessionType, isWayland, desktop, isArchFamily };
}

const LINUX_INFO = detectLinuxEnvironment();
if (LINUX_INFO && LINUX_INFO.isWayland) {
  app.commandLine.appendSwitch('ozone-platform-hint', 'auto');
  app.commandLine.appendSwitch('enable-features', 'WaylandWindowDecorations');
}

let mainWindow = null;
let tray = null;
let isQuitting = false;
let isSuspended = false;
let isOnBattery = false;
const desktopWindows = new Map();
const attachedWinInfo = new Map();
const lastPayloadSig = new Map();
let lastWinAttachStatus = null;
let rotationTimer = null;

function userDataDir() {
  return app.getPath('userData');
}
function mediaDir() {
  const d = path.join(userDataDir(), 'Media');
  fs.mkdirSync(d, { recursive: true });
  return d;
}
function libraryFile() {
  return path.join(userDataDir(), 'library.json');
}
function settingsFile() {
  return path.join(userDataDir(), 'settings.json');
}
function communityCacheFile() {
  return path.join(userDataDir(), 'community_catalog.json');
}
function presetsDir() {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, 'Presets');
  }
  return path.resolve(__dirname, '..', '..', 'Resources', 'Presets');
}
function winAttachScript() {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, 'win-attach.ps1');
  }
  return path.join(__dirname, 'win-attach.ps1');
}

function defaultAdjustments(interactive = false) {
  return {
    fitMode: 'fill',
    zoom: 1.0,
    offsetX: 0.0,
    offsetY: 0.0,
    flipHorizontal: false,
    flipVertical: false,
    brightness: 0.0,
    contrast: 1.0,
    saturation: 1.0,
    hueRotation: 0.0,
    blurRadius: 0.0,
    opacity: 1.0,
    vignette: 0.0,
    tintHex: '#00D4FF',
    tintStrength: 0.0,
    backdropHex: '#090B11',
    playbackSpeed: 1.0,
    webZoom: 1.0,
    hideScrollbars: true,
    interactiveMode: interactive,
    autoRefreshSeconds: 0,
    muteAudio: true,
    customCSS: '',
    customJS: ''
  };
}

function defaultSettings() {
  return {
    isWallpaperEnabled: true,
    globalPaused: false,
    globalMuted: true,
    mirrorAllDisplays: true,
    autoApplyChanges: true,
    performanceProfile: 'balanced',
    pauseOnBattery: false,
    rotationEnabled: false,
    rotationIntervalMinutes: 15,
    rotationShuffle: false,
    rotationScope: 'favorites',
    keepRunningInTray: true,
    showMenuBarIcon: true,
    showMatureContent: false,
    showAdvancedSearch: false,
    autoCheckUpdates: true,
    communityCatalogURL: DEFAULT_COMMUNITY_URL,
    communityAPIBaseURL: '',
    authorName: '',
    themeID: 'obsidian',
    selectedCustomThemeID: null,
    customThemes: [],
    syncPresetsToTheme: true,
    sidebarWidgets: ['playPause', 'mute'],
    reduceMotion: false,
    highContrast: false,
    largerControls: false,
    uiScale: 1.0,
    activeWallpaperByDisplay: {},
    lastSelectedDisplayKey: ALL_DISPLAYS_KEY
  };
}

let items = [];
let settings = defaultSettings();

function loadData() {
  try {
    if (fs.existsSync(libraryFile())) {
      items = JSON.parse(fs.readFileSync(libraryFile(), 'utf8'));
    }
  } catch { items = []; }

  try {
    if (fs.existsSync(settingsFile())) {
      settings = { ...defaultSettings(), ...JSON.parse(fs.readFileSync(settingsFile(), 'utf8')) };
      if (settings.communityCatalogURL && settings.communityCatalogURL.includes('JoshTheD/driftwall/')) {
        settings.communityCatalogURL = settings.communityCatalogURL.replace('JoshTheD/driftwall/', 'JoshTheD/Kinetidesk/');
      }
    }
  } catch { settings = defaultSettings(); }

  seedPresets();
  if (Object.keys(settings.activeWallpaperByDisplay).length === 0 && items.length > 0) {
    settings.activeWallpaperByDisplay[ALL_DISPLAYS_KEY] = items[0].id;
    persistSettings();
  }
}

function persistItems() {
  fs.mkdirSync(userDataDir(), { recursive: true });
  fs.writeFileSync(libraryFile(), JSON.stringify(items, null, 2));
}

function persistSettings() {
  fs.mkdirSync(userDataDir(), { recursive: true });
  fs.writeFileSync(settingsFile(), JSON.stringify(settings, null, 2));
}

function seedPresets() {
  const existing = new Set(items.filter(i => i.isBundledPreset).map(i => i.source));
  const defs = [
    ['Aurora Drift', 'web', 'aurora_drift.html', ['aurora', 'shader', 'interactive', 'night'], true, true],
    ['Prism Wave', 'gif', 'prism_wave.gif', ['abstract', 'neon', 'loop', 'waves'], true, false],
    ['Neon Synth Grid', 'web', 'neon_synth_grid.html', ['synthwave', 'retro', 'horizon', 'grid'], false, false],
    ['Starfall Bokeh', 'gif', 'starfall_bokeh.gif', ['bokeh', 'stars', 'ambient', 'dark'], false, false],
    ['Minimal Glass Clock', 'web', 'minimal_glass_clock.html', ['clock', 'minimal', 'glass', 'widget'], true, false],
    ['Rainy Lo-Fi Window', 'web', 'rainy_lofi_window.html', ['rain', 'lofi', 'cozy', 'city'], false, false]
  ];
  let changed = false;
  for (const [title, kind, source, tags, isFavorite, interactive] of defs) {
    if (!existing.has(source)) {
      items.push({
        id: crypto.randomUUID(),
        title,
        kind,
        source,
        isBundledPreset: true,
        isLocalFile: true,
        isFavorite,
        tags,
        dateAdded: new Date().toISOString(),
        adjustments: defaultAdjustments(interactive)
      });
      changed = true;
    }
  }
  if (changed) persistItems();
}

function resolveItemURL(item) {
  if (!item) return null;
  if (item.isBundledPreset) {
    const p = path.join(presetsDir(), item.source);
    return fs.existsSync(p) ? pathToFileURL(p).href : null;
  }
  if (item.isLocalFile) {
    const p = path.join(mediaDir(), item.source);
    if (fs.existsSync(p)) return pathToFileURL(p).href;
    return fs.existsSync(item.source) ? pathToFileURL(item.source).href : null;
  }
  return normalizeURL(item.source);
}

function normalizeURL(raw) {
  const s = String(raw || '').trim();
  if (!s) return null;
  if (s.startsWith('http://') || s.startsWith('https://')) return s;
  if (s.includes('://')) return null; // Reject unsafe schemes like javascript:, data:, file:
  return `https://${s}`;
}

function targetFPS() {
  if (settings.performanceProfile === 'eco') return 15;
  if (settings.performanceProfile === 'smooth') return 60;
  return 30;
}

function isEffectivelyPaused() {
  return !settings.isWallpaperEnabled || settings.globalPaused || isSuspended || (settings.pauseOnBattery && isOnBattery);
}

function getDisplays() {
  const primaryId = String(screen.getPrimaryDisplay().id);
  return screen.getAllDisplays().map((d, i) => ({
    id: String(d.id),
    name: d.label || `Display ${i + 1}`,
    resolutionText: `${d.bounds.width}×${d.bounds.height}`,
    isMain: String(d.id) === primaryId,
    bounds: d.bounds
  }));
}

function activeWallpaperForDisplay(displayKey) {
  if (settings.mirrorAllDisplays || displayKey === ALL_DISPLAYS_KEY) {
    const id = settings.activeWallpaperByDisplay[ALL_DISPLAYS_KEY];
    return items.find(i => i.id === id) || items[0] || null;
  }
  const id = settings.activeWallpaperByDisplay[displayKey] || settings.activeWallpaperByDisplay[ALL_DISPLAYS_KEY];
  return items.find(i => i.id === id) || items[0] || null;
}

function buildStatePayload() {
  return {
    items: items.map(i => ({ ...i, resolvedURL: resolveItemURL(i) })),
    settings,
    displays: getDisplays(),
    isPaused: isEffectivelyPaused(),
    version: app.getVersion(),
    platform: process.platform,
    linuxInfo: LINUX_INFO,
    winAttachStatus: lastWinAttachStatus
  };
}

function broadcastState() {
  const payload = buildStatePayload();
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send('dw:state-changed', payload);
  }
  syncDesktopWindows();
  rebuildTrayMenu();
}

function attachWindowsDesktop(id, win, display) {
  try {
    const buf = win.getNativeWindowHandle();
    const hwnd = buf.length === 8 ? buf.readBigInt64LE(0).toString() : String(buf.readInt32LE(0));
    const script = winAttachScript();
    const phys = screen.dipToScreenRect(null, display.bounds);
    const boundsKey = `${phys.x},${phys.y},${phys.width},${phys.height}`;
    if (!fs.existsSync(script)) {
      lastWinAttachStatus = 'FALLBACK_SCRIPT_MISSING';
      win.showInactive();
      return;
    }
    const args = [
      '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
      '-File', script,
      '-Hwnd', hwnd,
      '-X', String(Math.round(phys.x)),
      '-Y', String(Math.round(phys.y)),
      '-Width', String(Math.round(phys.width)),
      '-Height', String(Math.round(phys.height))
    ];
    execFile('powershell.exe', args, { windowsHide: true, timeout: 8000 }, (err, stdout, stderr) => {
      const out = String(stdout || '').trim();
      if (err) {
        console.warn('[KinetiDesk] win-attach error:', err.message, stderr);
      }
      lastWinAttachStatus = out || (err ? 'FALLBACK_ERROR' : 'FALLBACK_UNKNOWN');
      const attached = out.startsWith('ATTACHED_');
      attachedWinInfo.set(id, { boundsKey, attached, status: lastWinAttachStatus });
      if (!win.isDestroyed()) {
        if (attached) {
          win.showInactive();
        } else {
          // Never leave an unattached fullscreen window blocking user clicks or icons
          win.setIgnoreMouseEvents(true, { forward: false });
          win.showInactive();
          win.setAlwaysOnTop(false);
        }
        pushPayloadToDesktop(id, win, true);
      }
    });
  } catch (e) {
    lastWinAttachStatus = 'FALLBACK_EXCEPTION';
    if (!win.isDestroyed()) win.showInactive();
  }
}

function createDesktopWindow(display) {
  const id = String(display.id);
  const winOpts = {
    x: display.bounds.x,
    y: display.bounds.y,
    width: display.bounds.width,
    height: display.bounds.height,
    frame: false,
    thickFrame: false,
    transparent: false,
    backgroundColor: '#090B11',
    skipTaskbar: true,
    focusable: false,
    resizable: false,
    movable: false,
    minimizable: false,
    maximizable: false,
    fullscreenable: false,
    hasShadow: false,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      webviewTag: true,
      backgroundThrottling: false
    }
  };

  if (process.platform === 'linux' && !(LINUX_INFO && LINUX_INFO.isWayland)) {
    winOpts.type = 'desktop';
  }

  const win = new BrowserWindow(winOpts);
  win.setIgnoreMouseEvents(true, { forward: false });
  win.loadFile(path.join(__dirname, 'wallpaper.html'));
  win.on('closed', () => {
    desktopWindows.delete(id);
    attachedWinInfo.delete(id);
    lastPayloadSig.delete(id);
  });

  win.webContents.once('did-finish-load', () => {
    pushPayloadToDesktop(id, win, true);
  });

  win.once('ready-to-show', () => {
    if (process.platform === 'win32') {
      // Keep window hidden until Win32 reparenting completes (prevents startup flash over icons)
      attachWindowsDesktop(id, win, display);
    } else if (process.platform === 'linux') {
      win.setAlwaysOnTop(false);
      win.showInactive();
      pushPayloadToDesktop(id, win, true);
    } else {
      win.showInactive();
      pushPayloadToDesktop(id, win, true);
    }
  });

  desktopWindows.set(id, win);
  return win;
}

const BUILTIN_PALETTES = {
  obsidian: { key: 'obsidian', isLight: false, bg: '#0B0E14', panel: '#111620', card: '#151B27', elevated: '#1A2231', accent: '#00D4FF', accent2: '#6D5DFF', success: '#28E09B', warning: '#FFB84D', danger: '#FF5C75', text: '#F0F4FF', muted: '#95A2B8' },
  catppuccinMocha: { key: 'catppuccinMocha', isLight: false, bg: '#11111B', panel: '#181825', card: '#1E1E2E', elevated: '#313244', accent: '#CBA6F7', accent2: '#89DCEB', success: '#A6E3A1', warning: '#F9E2AF', danger: '#F38BA8', text: '#CDD6F4', muted: '#A6ADC8' },
  catppuccinMacchiato: { key: 'catppuccinMacchiato', isLight: false, bg: '#181926', panel: '#1E2030', card: '#24273A', elevated: '#363A4F', accent: '#C6A0F6', accent2: '#91D7E3', success: '#A6DA95', warning: '#EED49F', danger: '#ED8796', text: '#CAD3F5', muted: '#A5ADCB' },
  catppuccinFrappe: { key: 'catppuccinFrappe', isLight: false, bg: '#232634', panel: '#292C3C', card: '#303446', elevated: '#414559', accent: '#CA9EE6', accent2: '#99D1DB', success: '#A6D189', warning: '#E5C890', danger: '#E78284', text: '#C6D0F5', muted: '#A5ADCE' },
  catppuccinLatte: { key: 'catppuccinLatte', isLight: true, bg: '#EFF1F5', panel: '#E6E9EF', card: '#DCE0E8', elevated: '#CCD0DA', accent: '#8839EF', accent2: '#1E66F5', success: '#40A02B', warning: '#DF8E1D', danger: '#D20F39', text: '#4C4F69', muted: '#5C5F77' },
  gruvboxDark: { key: 'gruvboxDark', isLight: false, bg: '#1D2021', panel: '#282828', card: '#32302F', elevated: '#3C3836', accent: '#FE8019', accent2: '#FABD2F', success: '#B8BB26', warning: '#FABD2F', danger: '#FB4934', text: '#EBDBB2', muted: '#D5C4A1' },
  nord: { key: 'nord', isLight: false, bg: '#242933', panel: '#2E3440', card: '#3B4252', elevated: '#434C5E', accent: '#88C0D0', accent2: '#81A1C1', success: '#A3BE8C', warning: '#EBCB8B', danger: '#BF616A', text: '#ECEFF4', muted: '#D8DEE9' },
  tokyoNight: { key: 'tokyoNight', isLight: false, bg: '#13141C', panel: '#1A1B26', card: '#24283B', elevated: '#2F354D', accent: '#7AA2F7', accent2: '#BB9AF7', success: '#9ECE6A', warning: '#E0AF68', danger: '#F7768E', text: '#C0CAF5', muted: '#A9B1D6' },
  dracula: { key: 'dracula', isLight: false, bg: '#1E1F29', panel: '#282A36', card: '#313444', elevated: '#44475A', accent: '#BD93F9', accent2: '#FF79C6', success: '#50FA7B', warning: '#F1FA8C', danger: '#FF5555', text: '#F8F8F2', muted: '#C8C9DC' },
  rosePine: { key: 'rosePine', isLight: false, bg: '#12101B', panel: '#191724', card: '#1F1D2E', elevated: '#2A273F', accent: '#EBBCBA', accent2: '#C4A7E7', success: '#9CCFD8', warning: '#F6C177', danger: '#EB6F92', text: '#E0DEF4', muted: '#B8B5CE' }
};

function activeThemePalette() {
  if (settings.selectedCustomThemeID && Array.isArray(settings.customThemes)) {
    const found = settings.customThemes.find(t => t.id === settings.selectedCustomThemeID);
    if (found) return found;
  }
  return BUILTIN_PALETTES[settings.themeID] || BUILTIN_PALETTES.obsidian;
}

function pushPayloadToDesktop(displayId, win, force = false) {
  if (!win || win.isDestroyed()) return;
  const item = activeWallpaperForDisplay(displayId);
  if (!item) return;
  const resolvedURL = resolveItemURL(item);
  if (!resolvedURL) return;

  const winInfo = attachedWinInfo.get(displayId);
  const canInteract = (process.platform !== 'win32') || Boolean(winInfo && winInfo.attached);
  const interactive = canInteract && item.kind === 'web' && item.adjustments.interactiveMode;
  const pal = (settings.syncPresetsToTheme !== false && item.isBundledPreset) ? activeThemePalette() : null;
  const isPaused = isEffectivelyPaused();
  const isMuted = settings.globalMuted || item.adjustments.muteAudio;
  const fps = targetFPS();

  // Skip IPC + executeJavaScript completely when wallpaper render inputs haven't changed
  const sig = JSON.stringify([item.id, resolvedURL, item.adjustments, isPaused, isMuted, fps, pal ? pal.key : '']);
  if (!force && lastPayloadSig.get(displayId) === sig) return;
  lastPayloadSig.set(displayId, sig);

  win.setIgnoreMouseEvents(!interactive, { forward: false });
  win.webContents.send('dw:wallpaper-payload', {
    itemId: item.id,
    kind: item.kind,
    url: resolvedURL,
    adjustments: item.adjustments,
    isPaused,
    isMuted,
    maxFPS: fps,
    themePalette: pal
  });
}

function syncDesktopWindows() {
  try {
    const pal = activeThemePalette();
    nativeTheme.themeSource = pal && pal.isLight ? 'light' : 'dark';
  } catch {}

  if (!settings.isWallpaperEnabled) {
    for (const [, win] of desktopWindows) {
      if (!win.isDestroyed()) win.close();
    }
    desktopWindows.clear();
    attachedWinInfo.clear();
    lastPayloadSig.clear();
    return;
  }

  const displays = screen.getAllDisplays();
  const activeIds = new Set(displays.map(d => String(d.id)));

  for (const [id, win] of desktopWindows) {
    if (!activeIds.has(id)) {
      if (!win.isDestroyed()) win.close();
      desktopWindows.delete(id);
      attachedWinInfo.delete(id);
      lastPayloadSig.delete(id);
    }
  }

  for (const display of displays) {
    const id = String(display.id);
    let win = desktopWindows.get(id);
    if (!win || win.isDestroyed()) {
      win = createDesktopWindow(display);
    } else if (process.platform === 'win32') {
      // NEVER call win.setBounds() on a reparented WorkerW/Progman child window!
      // Only re-run Win32 attachment when monitor DPI/resolution/origin actually changed.
      const phys = screen.dipToScreenRect(null, display.bounds);
      const boundsKey = `${phys.x},${phys.y},${phys.width},${phys.height}`;
      const info = attachedWinInfo.get(id);
      if (info && info.boundsKey !== boundsKey) {
        attachWindowsDesktop(id, win, display);
      } else {
        pushPayloadToDesktop(id, win);
      }
    } else {
      win.setBounds(display.bounds);
      pushPayloadToDesktop(id, win);
    }
  }
}

function createMainWindow() {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.show();
    mainWindow.focus();
    return;
  }

  const iconPath = path.join(__dirname, '..', 'build', 'icon.png');
  mainWindow = new BrowserWindow({
    width: 1260,
    height: 790,
    minWidth: 1020,
    minHeight: 640,
    title: 'KinetiDesk Studio',
    backgroundColor: '#0B0E14',
    icon: fs.existsSync(iconPath) ? iconPath : undefined,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      webviewTag: true
    }
  });

  mainWindow.setMenuBarVisibility(false);
  mainWindow.loadFile(path.join(__dirname, 'index.html'));

  mainWindow.on('close', (e) => {
    if (!isQuitting && settings.keepRunningInTray) {
      e.preventDefault();
      mainWindow.hide();
    }
  });
}

function rebuildTrayMenu() {
  if (!tray) return;
  const active = activeWallpaperForDisplay(ALL_DISPLAYS_KEY);
  const template = [
    { label: active ? `Active: ${active.title}` : 'KinetiDesk', enabled: false },
    { type: 'separator' },
    {
      label: settings.globalPaused ? 'Resume Animation' : 'Pause Animation',
      click: () => { settings.globalPaused = !settings.globalPaused; persistSettings(); broadcastState(); }
    },
    {
      label: settings.globalMuted ? 'Unmute Audio' : 'Mute Audio',
      click: () => { settings.globalMuted = !settings.globalMuted; persistSettings(); broadcastState(); }
    },
    {
      label: 'Next Wallpaper',
      click: () => rotateNext()
    },
    {
      label: `Performance: ${targetFPS()} FPS`,
      submenu: [
        { label: 'Eco (15 FPS)', type: 'radio', checked: settings.performanceProfile === 'eco', click: () => { settings.performanceProfile = 'eco'; persistSettings(); broadcastState(); } },
        { label: 'Balanced (30 FPS)', type: 'radio', checked: settings.performanceProfile === 'balanced', click: () => { settings.performanceProfile = 'balanced'; persistSettings(); broadcastState(); } },
        { label: 'Smooth (60 FPS)', type: 'radio', checked: settings.performanceProfile === 'smooth', click: () => { settings.performanceProfile = 'smooth'; persistSettings(); broadcastState(); } }
      ]
    },
    { type: 'separator' },
    { label: 'Open KinetiDesk Studio', click: () => createMainWindow() },
    { label: 'Check for Updates…', click: () => { createMainWindow(); checkForUpdates(true); } },
    { type: 'separator' },
    { label: 'Quit KinetiDesk', click: () => { isQuitting = true; app.quit(); } }
  ];
  tray.setContextMenu(Menu.buildFromTemplate(template));
}

function setupTray() {
  if (settings.showMenuBarIcon === false) {
    if (tray) { tray.destroy(); tray = null; }
    return;
  }
  if (tray) { rebuildTrayMenu(); return; }
  const iconPath = path.join(__dirname, '..', 'build', 'icon.png');
  const icon = fs.existsSync(iconPath)
    ? nativeImage.createFromPath(iconPath).resize({ width: 18, height: 18 })
    : nativeImage.createEmpty();
  tray = new Tray(icon);
  tray.setToolTip('KinetiDesk Live Wallpaper Studio');
  tray.on('click', () => createMainWindow());
  rebuildTrayMenu();
}

function rotateNext() {
  let pool = items;
  if (settings.rotationScope === 'favorites') {
    const favs = items.filter(i => i.isFavorite);
    if (favs.length > 0) pool = favs;
  } else if (settings.rotationScope === 'gifs') {
    pool = items.filter(i => i.kind === 'gif');
  } else if (settings.rotationScope === 'web') {
    pool = items.filter(i => i.kind === 'web');
  }
  if (pool.length === 0) return;

  const cur = activeWallpaperForDisplay(ALL_DISPLAYS_KEY);
  let next;
  if (settings.rotationShuffle && pool.length > 1) {
    const candidates = pool.filter(i => !cur || i.id !== cur.id);
    next = candidates[Math.floor(Math.random() * candidates.length)];
  } else {
    const idx = cur ? pool.findIndex(i => i.id === cur.id) : -1;
    next = pool[(idx + 1) % pool.length];
  }
  applyToDisplay(next.id, ALL_DISPLAYS_KEY);
}

function rebuildRotationTimer() {
  if (rotationTimer) { clearInterval(rotationTimer); rotationTimer = null; }
  if (!settings.rotationEnabled) return;
  const ms = Math.max(1, settings.rotationIntervalMinutes || 15) * 60 * 1000;
  rotationTimer = setInterval(() => {
    if (!isEffectivelyPaused()) rotateNext();
  }, ms);
}

function applyToDisplay(itemId, displayKey) {
  if (displayKey === ALL_DISPLAYS_KEY || settings.mirrorAllDisplays) {
    settings.activeWallpaperByDisplay[ALL_DISPLAYS_KEY] = itemId;
    if (settings.mirrorAllDisplays) {
      for (const d of getDisplays()) {
        settings.activeWallpaperByDisplay[d.id] = itemId;
      }
    }
  } else {
    settings.activeWallpaperByDisplay[displayKey] = itemId;
  }
  settings.isWallpaperEnabled = true;
  persistSettings();
  broadcastState();
}

function fetchBuffer(urlStr, redirects = 0) {
  return new Promise((resolve, reject) => {
    if (redirects > 6) return reject(new Error('Too many redirects'));
    const client = urlStr.startsWith('https') ? https : http;
    const req = client.get(urlStr, { headers: { 'User-Agent': `KinetiDesk/${app.getVersion()}` } }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        return resolve(fetchBuffer(res.headers.location, redirects + 1));
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return reject(new Error(`HTTP ${res.statusCode}`));
      }
      const chunks = [];
      res.on('data', c => chunks.push(c));
      res.on('end', () => resolve(Buffer.concat(chunks)));
    });
    req.setTimeout(25000, () => req.destroy(new Error('Request timed out')));
    req.on('error', reject);
  });
}

function isNewerVersion(candidate, current) {
  const norm = v => String(v || '').replace(/^v/i, '').split('-')[0].split('.').map(n => parseInt(n, 10) || 0);
  const a = norm(candidate);
  const b = norm(current);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const av = a[i] || 0;
    const bv = b[i] || 0;
    if (av !== bv) return av > bv;
  }
  return false;
}

async function checkForUpdates(manual = false) {
  try {
    const buf = await fetchBuffer(`https://api.github.com/repos/${REPO_OWNER}/${REPO_NAME}/releases/latest`);
    const json = JSON.parse(buf.toString('utf8'));
    const version = String(json.tag_name || '').replace(/^v/i, '');
    if (isNewerVersion(version, app.getVersion())) {
      const assets = Array.isArray(json.assets) ? json.assets : [];
      const wanted = process.platform === 'win32' ? 'windows' : 'linux';
      const asset = assets.find(a => String(a.name || '').toLowerCase().includes(wanted));
      const info = {
        version,
        title: json.name || `KinetiDesk v${version}`,
        notes: json.body || '',
        htmlURL: json.html_url,
        downloadURL: asset ? asset.browser_download_url : json.html_url,
        assetName: asset ? asset.name : null
      };
      if (mainWindow && !mainWindow.isDestroyed()) {
        mainWindow.webContents.send('dw:update-available', info);
      }
      return { ok: true, available: true, info };
    }
    return { ok: true, available: false, version: app.getVersion() };
  } catch (err) {
    return { ok: false, error: err.message };
  }
}

// MARK: - IPC Handlers

ipcMain.handle('dw:get-state', () => buildStatePayload());
ipcMain.handle('dw:get-version', () => app.getVersion());
ipcMain.handle('dw:save-items', (_e, newItems) => {
  items = newItems;
  persistItems();
  broadcastState();
  return true;
});
ipcMain.handle('dw:save-settings', (_e, newSettings) => {
  settings = { ...settings, ...newSettings };
  persistSettings();
  rebuildRotationTimer();
  setupTray();
  broadcastState();
  return true;
});
ipcMain.handle('dw:apply', (_e, itemId, displayKey) => {
  applyToDisplay(itemId, displayKey || ALL_DISPLAYS_KEY);
  return true;
});
ipcMain.handle('dw:apply-all', (_e, itemId) => {
  settings.activeWallpaperByDisplay[ALL_DISPLAYS_KEY] = itemId;
  for (const d of getDisplays()) settings.activeWallpaperByDisplay[d.id] = itemId;
  settings.isWallpaperEnabled = true;
  persistSettings();
  broadcastState();
  return true;
});
ipcMain.handle('dw:toggle-pause', () => {
  settings.globalPaused = !settings.globalPaused;
  persistSettings();
  broadcastState();
  return settings.globalPaused;
});
ipcMain.handle('dw:toggle-mute', () => {
  settings.globalMuted = !settings.globalMuted;
  persistSettings();
  broadcastState();
  return settings.globalMuted;
});
ipcMain.handle('dw:rotate-next', () => {
  rotateNext();
  return true;
});
ipcMain.handle('dw:import-files', async (_e, kind) => {
  const filters = kind === 'html'
    ? [{ name: 'HTML Pages', extensions: ['html', 'htm'] }]
    : [{ name: 'Media Wallpapers', extensions: ['gif', 'mp4', 'mov', 'm4v', 'webm', 'png', 'jpg', 'jpeg', 'webp', 'bmp'] }];
  const res = await dialog.showOpenDialog(mainWindow, {
    properties: ['openFile', 'multiSelections'],
    filters
  });
  if (res.canceled || res.filePaths.length === 0) return [];
  const added = [];
  for (const srcPath of res.filePaths) {
    const ext = path.extname(srcPath).toLowerCase() || (kind === 'html' ? '.html' : '.gif');
    const cleanExt = ext.replace('.', '');
    const inferredKind = kind === 'html' ? 'web'
      : (['mp4', 'mov', 'm4v', 'webm'].includes(cleanExt) ? 'video'
        : (['png', 'jpg', 'jpeg', 'webp', 'bmp'].includes(cleanExt) ? 'image' : 'gif'));
    const destName = `${crypto.randomUUID()}${ext}`;
    fs.copyFileSync(srcPath, path.join(mediaDir(), destName));
    const item = {
      id: crypto.randomUUID(),
      title: path.basename(srcPath, path.extname(srcPath)),
      kind: inferredKind,
      source: destName,
      isBundledPreset: false,
      isLocalFile: true,
      isFavorite: false,
      tags: ['imported', inferredKind, cleanExt],
      dateAdded: new Date().toISOString(),
      adjustments: defaultAdjustments(false)
    };
    items.unshift(item);
    added.push({ ...item, resolvedURL: resolveItemURL(item) });
  }
  persistItems();
  broadcastState();
  return added;
});
ipcMain.handle('dw:import-gif-bytes', (_e, title, bytes, tags) => {
  const destName = `${crypto.randomUUID()}.gif`;
  fs.writeFileSync(path.join(mediaDir(), destName), Buffer.from(bytes));
  const item = {
    id: crypto.randomUUID(),
    title: title || 'Custom GIF',
    kind: 'gif',
    source: destName,
    isBundledPreset: false,
    isLocalFile: true,
    isFavorite: false,
    tags: Array.isArray(tags) && tags.length ? tags : ['studio', 'gif'],
    dateAdded: new Date().toISOString(),
    adjustments: defaultAdjustments(false)
  };
  items.unshift(item);
  persistItems();
  broadcastState();
  return { ...item, resolvedURL: resolveItemURL(item) };
});
ipcMain.handle('dw:import-gif-url', async (_e, rawUrl, title) => {
  const url = normalizeURL(rawUrl);
  if (!url) throw new Error('Invalid GIF URL');
  const buf = await fetchBuffer(url);
  const destName = `${crypto.randomUUID()}.gif`;
  fs.writeFileSync(path.join(mediaDir(), destName), buf);
  const fallback = path.basename(new URL(url).pathname, '.gif') || 'Web GIF';
  const item = {
    id: crypto.randomUUID(),
    title: (title || '').trim() || fallback,
    kind: 'gif',
    source: destName,
    isBundledPreset: false,
    isLocalFile: true,
    isFavorite: false,
    tags: ['gif', 'url'],
    dateAdded: new Date().toISOString(),
    adjustments: defaultAdjustments(false)
  };
  items.unshift(item);
  persistItems();
  broadcastState();
  return { ...item, resolvedURL: resolveItemURL(item) };
});
ipcMain.handle('dw:add-website', (_e, payload) => {
  const url = normalizeURL(payload.url);
  if (!url) throw new Error('Invalid website URL');
  let host = url;
  try { host = new URL(url).hostname; } catch {}
  const item = {
    id: crypto.randomUUID(),
    title: (payload.title || '').trim() || host,
    kind: 'web',
    source: url,
    isBundledPreset: false,
    isLocalFile: false,
    isFavorite: false,
    tags: ['web'],
    dateAdded: new Date().toISOString(),
    adjustments: {
      ...defaultAdjustments(Boolean(payload.interactive)),
      hideScrollbars: payload.hideScrollbars !== false,
      autoRefreshSeconds: Number(payload.autoRefreshSeconds) || 0
    }
  };
  items.unshift(item);
  persistItems();
  broadcastState();
  return { ...item, resolvedURL: resolveItemURL(item) };
});
ipcMain.handle('dw:delete-item', (_e, id) => {
  const idx = items.findIndex(i => i.id === id);
  if (idx === -1) return false;
  const item = items[idx];
  if (!item.isBundledPreset && item.isLocalFile) {
    try { fs.unlinkSync(path.join(mediaDir(), item.source)); } catch {}
  }
  items.splice(idx, 1);
  // Remove dangling activeWallpaperByDisplay entries pointing to deleted item
  let settingsChanged = false;
  for (const [k, v] of Object.entries(settings.activeWallpaperByDisplay || {})) {
    if (v === id) { delete settings.activeWallpaperByDisplay[k]; settingsChanged = true; }
  }
  if (settingsChanged) persistSettings();
  persistItems();
  broadcastState();
  return true;
});
ipcMain.handle('dw:duplicate-item', (_e, id) => {
  const orig = items.find(i => i.id === id);
  if (!orig) return null;
  const copy = JSON.parse(JSON.stringify(orig));
  copy.id = crypto.randomUUID();
  copy.title = `${orig.title} Copy`;
  copy.dateAdded = new Date().toISOString();
  if (!orig.isBundledPreset && orig.isLocalFile) {
    const ext = path.extname(orig.source) || '.gif';
    const destName = `${crypto.randomUUID()}${ext}`;
    try {
      fs.copyFileSync(path.join(mediaDir(), orig.source), path.join(mediaDir(), destName));
      copy.source = destName;
    } catch {}
  }
  items.unshift(copy);
  persistItems();
  broadcastState();
  return { ...copy, resolvedURL: resolveItemURL(copy) };
});
ipcMain.handle('dw:toggle-favorite', (_e, id) => {
  const item = items.find(i => i.id === id);
  if (!item) return false;
  item.isFavorite = !item.isFavorite;
  persistItems();
  broadcastState();
  return item.isFavorite;
});
ipcMain.handle('dw:reveal-item', (_e, id) => {
  const item = items.find(i => i.id === id);
  if (!item || !item.isLocalFile) return false;
  const target = item.isBundledPreset ? path.join(presetsDir(), item.source) : path.join(mediaDir(), item.source);
  if (fs.existsSync(target)) {
    shell.showItemInFolder(target);
    return true;
  }
  return false;
});
ipcMain.handle('dw:open-external', (_e, url) => {
  try {
    const parsed = new URL(String(url || ''));
    if (parsed.protocol === 'https:' || parsed.protocol === 'http:') {
      shell.openExternal(parsed.href);
      return true;
    }
  } catch {}
  return false;
});
function normalizedCommunityAPI(override) {
  return String(override !== undefined ? override : (settings.communityAPIBaseURL || '')).trim().replace(/\/+$/, '');
}
function inferMediaExt(urlStr, kind) {
  try {
    const ext = path.extname(new URL(urlStr).pathname).toLowerCase().replace('.', '');
    if (ext) return ext;
  } catch {}
  if (kind === 'video') return 'mp4';
  if (kind === 'image') return 'png';
  return 'gif';
}
function mimeForExt(ext) {
  const m = {
    gif: 'image/gif', mp4: 'video/mp4', mov: 'video/quicktime', m4v: 'video/x-m4v', webm: 'video/webm',
    png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp', heic: 'image/heic'
  };
  return m[ext] || 'application/octet-stream';
}

ipcMain.handle('dw:community-fetch', async () => {
  const api = normalizedCommunityAPI();
  const target = api ? `${api}/api/catalog` : (settings.communityCatalogURL || DEFAULT_COMMUNITY_URL);
  try {
    const buf = await fetchBuffer(target);
    const catalog = JSON.parse(buf.toString('utf8'));
    fs.writeFileSync(communityCacheFile(), JSON.stringify(catalog, null, 2));
    return { ok: true, direct: Boolean(api), items: catalog.items || [], updatedAt: catalog.updatedAt || null };
  } catch (err) {
    if (fs.existsSync(communityCacheFile())) {
      const cached = JSON.parse(fs.readFileSync(communityCacheFile(), 'utf8'));
      return { ok: true, cached: true, direct: Boolean(api), items: cached.items || [], error: err.message };
    }
    return { ok: false, direct: Boolean(api), items: [], error: err.message };
  }
});
ipcMain.handle('dw:community-health', async (_e, baseURL) => {
  const api = normalizedCommunityAPI(baseURL);
  if (!api) return { ok: false, error: 'Enter a valid Worker URL first.' };
  try {
    const res = await fetch(`${api}/api/health`);
    const data = await res.json();
    if (!res.ok || !data.ok) return { ok: false, error: data.error || `HTTP ${res.status}` };
    return data;
  } catch (err) {
    return { ok: false, error: err.message };
  }
});
ipcMain.handle('dw:community-upload', async (_e, payload) => {
  const api = normalizedCommunityAPI();
  if (!api) throw new Error('Community API URL is not configured. Set it in Settings → Updates.');
  const form = new FormData();
  form.set('title', payload.title || 'Community Wallpaper');
  form.set('author', payload.author || 'Community');
  form.set('description', payload.description || '');
  form.set('tags', Array.isArray(payload.tags) ? payload.tags.join(',') : (payload.tags || 'community'));
  form.set('ageRating', payload.ageRating === '18+' ? '18+' : 'everyone');
  form.set('requestApproval', payload.requestApproval ? '1' : '0');
  form.set('dominantColors', JSON.stringify(payload.dominantColors || []));
  form.set('safetyReasons', JSON.stringify(payload.safetyReasons || []));
  if (payload.width) form.set('width', String(payload.width));
  if (payload.height) form.set('height', String(payload.height));
  if (payload.bytes && payload.fileName) {
    const ext = path.extname(payload.fileName).toLowerCase().replace('.', '');
    const blob = new Blob([Buffer.from(payload.bytes)], { type: mimeForExt(ext) });
    form.set('file', blob, payload.fileName);
  } else if (payload.directURL) {
    form.set('directURL', payload.directURL);
  } else {
    throw new Error('Choose a file or enter a direct media URL.');
  }
  const res = await fetch(`${api}/api/upload`, { method: 'POST', body: form });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.ok) throw new Error(data.error || `Upload failed (HTTP ${res.status})`);
  return data;
});
ipcMain.handle('dw:community-admin-pending', async (_e, adminKey) => {
  const api = normalizedCommunityAPI();
  if (!api) throw new Error('Configure Community API URL in Settings first.');
  const res = await fetch(`${api}/api/admin/pending`, { headers: { 'X-Admin-Key': String(adminKey || '') } });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.ok) throw new Error(data.error || `HTTP ${res.status}`);
  return data.items || [];
});
ipcMain.handle('dw:community-admin-moderate', async (_e, id, action, adminKey) => {
  const api = normalizedCommunityAPI();
  if (!api) throw new Error('Configure Community API URL in Settings first.');
  const res = await fetch(`${api}/api/admin/moderate`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Admin-Key': String(adminKey || '') },
    body: JSON.stringify({ id, action })
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.ok) throw new Error(data.error || `HTTP ${res.status}`);
  return data;
});
ipcMain.handle('dw:community-install', async (_e, commItem) => {
  if (commItem.kind === 'gif' || commItem.kind === 'video' || commItem.kind === 'image') {
    const buf = await fetchBuffer(commItem.url);
    const ext = inferMediaExt(commItem.url, commItem.kind);
    const destName = `${crypto.randomUUID()}.${ext}`;
    fs.writeFileSync(path.join(mediaDir(), destName), buf);
    const item = {
      id: crypto.randomUUID(),
      title: commItem.title,
      kind: commItem.kind,
      source: destName,
      isBundledPreset: false,
      isLocalFile: true,
      isFavorite: false,
      tags: Array.from(new Set([...(commItem.tags || []), 'community', `community:${commItem.id}`])),
      width: commItem.width || null,
      height: commItem.height || null,
      dominantColors: Array.isArray(commItem.dominantColors) ? commItem.dominantColors : [],
      dateAdded: new Date().toISOString(),
      adjustments: defaultAdjustments(false)
    };
    items.unshift(item);
    persistItems();
    applyToDisplay(item.id, ALL_DISPLAYS_KEY);
    return { ...item, resolvedURL: resolveItemURL(item) };
  }
  const item = {
    id: crypto.randomUUID(),
    title: commItem.title,
    kind: 'web',
    source: commItem.url,
    isBundledPreset: false,
    isLocalFile: false,
    isFavorite: false,
    tags: Array.from(new Set([...(commItem.tags || []), 'community', `community:${commItem.id}`])),
    dateAdded: new Date().toISOString(),
    adjustments: defaultAdjustments(true)
  };
  items.unshift(item);
  persistItems();
  applyToDisplay(item.id, ALL_DISPLAYS_KEY);
  return { ...item, resolvedURL: resolveItemURL(item) };
});
ipcMain.handle('dw:check-updates', (_e, manual) => checkForUpdates(Boolean(manual)));

// MARK: - App Lifecycle

const singleLock = app.requestSingleInstanceLock();
if (!singleLock) {
  app.quit();
} else {
  app.on('second-instance', () => createMainWindow());

  app.whenReady().then(() => {
    loadData();
    try { isOnBattery = powerMonitor.isOnBatteryPower(); } catch {}
    setupTray();
    createMainWindow();
    syncDesktopWindows();
    rebuildRotationTimer();

    screen.on('display-added', () => broadcastState());
    screen.on('display-removed', () => broadcastState());
    screen.on('display-metrics-changed', () => broadcastState());

    powerMonitor.on('suspend', () => { isSuspended = true; broadcastState(); });
    powerMonitor.on('lock-screen', () => { isSuspended = true; broadcastState(); });
    powerMonitor.on('resume', () => { isSuspended = false; broadcastState(); });
    powerMonitor.on('unlock-screen', () => { isSuspended = false; broadcastState(); });
    powerMonitor.on('on-battery', () => { isOnBattery = true; broadcastState(); });
    powerMonitor.on('on-ac', () => { isOnBattery = false; broadcastState(); });

    if (settings.autoCheckUpdates) {
      setTimeout(() => checkForUpdates(false), 5000);
    }
  });

  app.on('before-quit', () => { isQuitting = true; });
  app.on('window-all-closed', () => {
    if (!settings.keepRunningInTray) app.quit();
  });
}
