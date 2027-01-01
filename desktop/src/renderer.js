let state = { items: [], settings: {}, displays: [], isPaused: false, version: '1.5.1' };
const staticGIFThumbCache = new Map();
let renderRAF = null;
let searchDebounce = null;
let commSearchDebounce = null;
let studioRAF = null;
let studioLastFrame = 0;

function scheduleRender() {
  if (renderRAF !== null) return;
  renderRAF = requestAnimationFrame(() => {
    renderRAF = null;
    renderAll();
  });
}

function getStaticGIFThumb(url, imgEl) {
  if (!url) return null;
  if (staticGIFThumbCache.has(url)) return staticGIFThumbCache.get(url);
  // Decode frame 0 once offscreen so idle gallery cards never animate dozens of full GIFs simultaneously
  const probe = new Image();
  probe.decoding = 'async';
  probe.onload = () => {
    try {
      const w = Math.min(480, probe.naturalWidth || 320);
      const h = Math.min(300, probe.naturalHeight || 200);
      const cv = document.createElement('canvas');
      cv.width = w; cv.height = h;
      cv.getContext('2d').drawImage(probe, 0, 0, w, h);
      const dataURL = cv.toDataURL('image/png');
      staticGIFThumbCache.set(url, dataURL);
      if (imgEl && imgEl.dataset.animating !== '1' && imgEl.dataset.orig === url) {
        imgEl.src = dataURL;
      }
    } catch {}
  };
  probe.src = url;
  return null;
}
let section = 'library';
let filter = 'all';
let selectedId = null;
let activeTab = 'adjust';
let communityItems = [];
let commTag = 'All';

// Studio state
const STUDIO_EFFECTS = [
  ['kenBurns', 'Ken Burns Drift'],
  ['pulse', 'Breathing Pulse'],
  ['parallax', 'Float Drift'],
  ['shimmer', 'Color Shimmer'],
  ['particles', 'Floating Bokeh'],
  ['rain', 'Soft Rain'],
  ['slideshow', 'Cross-Fade Loop']
];
let studioEffect = 'kenBurns';
let studioImages = [];
let studioProgress = 0;

function $(id) { return document.getElementById(id); }

function showToast(msg) {
  const el = $('toast');
  el.textContent = msg;
  el.classList.remove('hidden');
  clearTimeout(window.__toastT);
  window.__toastT = setTimeout(() => el.classList.add('hidden'), 2400);
}

function activeWallpaper() {
  const key = state.settings.lastSelectedDisplayKey || 'ALL';
  const id = state.settings.activeWallpaperByDisplay?.[key] || state.settings.activeWallpaperByDisplay?.ALL;
  return state.items.find(i => i.id === id) || state.items[0] || null;
}

function selectedItem() {
  return state.items.find(i => i.id === selectedId) || null;
}

function wcagAccentInk(hex) {
  const clean = String(hex || '#00D4FF').replace(/[^0-9a-f]/gi, '');
  const full = clean.length === 3 ? clean.split('').map(c => c + c).join('') : clean.padEnd(6, '0');
  const num = parseInt(full.slice(0, 6), 16);
  const lin = (c) => { const s = c / 255; return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4); };
  const lum = 0.2126 * lin((num >> 16) & 255) + 0.7152 * lin((num >> 8) & 255) + 0.0722 * lin(num & 255);
  const whiteC = 1.05 / (lum + 0.05);
  const darkL = 0.0063; // #11131A linearized luminance
  const darkC = (Math.max(lum, darkL) + 0.05) / (Math.min(lum, darkL) + 0.05);
  return darkC >= whiteC ? '#11131A' : '#FFFFFF';
}

function applyActiveTheme() {
  const s = state.settings || {};
  const root = document.documentElement;
  root.classList.toggle('a11y-reduce-motion', Boolean(s.reduceMotion));
  root.classList.toggle('a11y-high-contrast', Boolean(s.highContrast));
  root.classList.toggle('a11y-large-controls', Boolean(s.largerControls));
  root.style.setProperty('--ui-scale', String(s.uiScale || 1));
  const custom = s.selectedCustomThemeID && Array.isArray(s.customThemes)
    ? s.customThemes.find(t => t.id === s.selectedCustomThemeID)
    : null;
  if (custom) {
    root.setAttribute('data-theme', 'custom');
    const vars = {
      '--bg': custom.bg, '--panel': custom.panel, '--card': custom.card, '--elev': custom.elevated,
      '--accent': custom.accent, '--accent2': custom.accent2, '--text': custom.text, '--muted': custom.muted,
      '--accent-ink': wcagAccentInk(custom.accent)
    };
    for (const [k, v] of Object.entries(vars)) if (v) root.style.setProperty(k, v);
  } else {
    root.setAttribute('data-theme', s.themeID || 'obsidian');
    ['--bg', '--panel', '--card', '--elev', '--accent', '--accent2', '--text', '--muted', '--accent-ink'].forEach(k => root.style.removeProperty(k));
  }
}

function renderAll() {
  const s = state.settings;
  const active = activeWallpaper();
  if (!selectedId && active) selectedId = active.id;

  // Theme & Status
  applyActiveTheme();
  if ($('brand-version')) $('brand-version').textContent = `v${state.version || '1.5.1'}`;
  $('status-dot').className = 'dot' + (state.isPaused ? ' paused' : '');
  $('status-text').textContent = state.isPaused ? 'Paused' : 'Live on Desktop';
  renderSidebarWidgets();
  $('chk-mirror').checked = s.mirrorAllDisplays !== false;
  $('chk-rotate').checked = Boolean(s.rotationEnabled);
  $('rotation-hint').textContent = s.rotationEnabled
    ? `Every ${s.rotationIntervalMinutes || 15}m • ${s.rotationScope || 'favorites'}`
    : 'Auto-rotate favorites on a timer';

  // Counts
  $('nav-count-lib').textContent = state.items.length;
  $('nav-count-comm').textContent = communityItems.length;
  $('flt-all').textContent = state.items.length;
  $('flt-gif').textContent = state.items.filter(i => i.kind === 'gif').length;
  if ($('flt-video')) $('flt-video').textContent = state.items.filter(i => i.kind === 'video').length;
  if ($('flt-image')) $('flt-image').textContent = state.items.filter(i => i.kind === 'image').length;
  $('flt-web').textContent = state.items.filter(i => i.kind === 'web').length;
  $('flt-fav').textContent = state.items.filter(i => i.isFavorite).length;
  $('flt-preset').textContent = state.items.filter(i => i.isBundledPreset).length;

  renderDisplays();
  renderHero(active);
  if (section === 'library') {
    renderGallery(active);
    renderInspector(active);
  } else {
    // Unload live Inspector iframe when hidden so background shaders never steal GPU from Studio/Community
    const pv = $('insp-preview');
    if (pv && pv.querySelector('iframe')) {
      pv.innerHTML = '';
      pv.dataset.key = '';
    }
  }
  if (section === 'community') renderCommunity();

  $('filters-block').classList.toggle('hidden', section !== 'library');
  $('inspector').classList.toggle('hidden', section !== 'library');
}

function renderDisplays() {
  const list = $('displays-list');
  list.innerHTML = '';
  const allKey = 'ALL';
  const mk = (key, label) => {
    const b = document.createElement('button');
    const isSel = (state.settings.lastSelectedDisplayKey || 'ALL') === key;
    b.className = 'nav-item sub' + (isSel ? ' active' : '');
    b.setAttribute('aria-pressed', String(isSel));
    b.innerHTML = `<span>${escapeHTML(label)}</span>`;
    b.onclick = () => {
      state.settings.lastSelectedDisplayKey = key;
      if (key !== 'ALL') state.settings.mirrorAllDisplays = false;
      window.driftwall.saveSettings({ lastSelectedDisplayKey: key, mirrorAllDisplays: state.settings.mirrorAllDisplays });
    };
    list.appendChild(b);
  };
  mk(allKey, 'All Displays');
  for (const d of state.displays) {
    mk(d.id, `${d.name} (${d.resolutionText})`);
  }
}

function presetThumbURL(item) {
  if (!item || !item.resolvedURL) return null;
  if (item.kind === 'gif' || item.kind === 'image') return item.resolvedURL;
  if (item.isBundledPreset && item.resolvedURL.endsWith('.html')) {
    return item.resolvedURL.replace(/\.html$/, '.png');
  }
  return null;
}

function renderHero(active) {
  const hero = $('hero-banner');
  if (!active) { hero.classList.add('hidden'); return; }
  hero.classList.remove('hidden');
  $('hero-title').textContent = active.title;
  $('hero-sub').textContent = active.isBundledPreset ? 'Built-in Preset' : active.source;
  $('hero-badge').textContent = state.isPaused ? 'PAUSED' : 'CURRENTLY RUNNING';
  $('hero-pause').textContent = state.settings.globalPaused ? 'Resume' : 'Pause';
  const ht = $('hero-thumb');
  const thumbURL = presetThumbURL(active);
  const heroKey = `${active.id}:${thumbURL || ''}`;
  if (ht.dataset.key !== heroKey) {
    ht.dataset.key = heroKey;
    ht.innerHTML = thumbURL
      ? `<img src="${escapeHTML(staticGIFThumbCache.get(thumbURL) || thumbURL)}" decoding="async" alt="">`
      : `<div style="display:grid;place-items:center;height:100%;font-size:11px;color:#9B7CFF;font-weight:700">${active.kind.toUpperCase()}</div>`;
    if (active.kind === 'gif' && thumbURL && !staticGIFThumbCache.has(thumbURL)) {
      const heroImg = ht.querySelector('img');
      if (heroImg) { heroImg.dataset.orig = thumbURL; getStaticGIFThumb(thumbURL, heroImg); }
    }
  }
}

function filteredItems() {
  const q = $('search-input').value.trim().toLowerCase();
  const sort = $('sort-select').value;
  let arr = state.items.filter(i => {
    if (filter === 'gif' && i.kind !== 'gif') return false;
    if (filter === 'video' && i.kind !== 'video') return false;
    if (filter === 'image' && i.kind !== 'image') return false;
    if (filter === 'web' && i.kind !== 'web') return false;
    if (filter === 'fav' && !i.isFavorite) return false;
    if (filter === 'preset' && !i.isBundledPreset) return false;
    if (q) {
      const hay = `${i.title} ${i.source} ${(i.tags || []).join(' ')}`.toLowerCase();
      if (!hay.includes(q)) return false;
    }
    return true;
  });
  if (sort === 'name') arr.sort((a, b) => a.title.localeCompare(b.title));
  else if (sort === 'fav') arr.sort((a, b) => (b.isFavorite - a.isFavorite) || a.title.localeCompare(b.title));
  else if (sort === 'type') arr.sort((a, b) => a.kind.localeCompare(b.kind) || a.title.localeCompare(b.title));
  else arr.sort((a, b) => String(b.dateAdded).localeCompare(String(a.dateAdded)));
  return arr;
}

function renderGallery(active) {
  const grid = $('gallery-grid');
  grid.innerHTML = '';
  for (const item of filteredItems()) {
    const isAct = active && active.id === item.id;
    const isSel = selectedId === item.id;
    const card = document.createElement('div');
    card.className = `card${isSel ? ' selected' : ''}${isAct ? ' active' : ''}`;
    card.setAttribute('role', 'button');
    card.setAttribute('tabindex', '0');
    card.setAttribute('aria-pressed', String(isSel));
    card.setAttribute('aria-label', `${item.title}, ${item.kind.toUpperCase()}${isAct ? ', active' : ''}`);
    card.onkeydown = (e) => {
      if (e.key === 'Enter') { selectedId = item.id; window.driftwall.applyWallpaper(item.id, state.settings.lastSelectedDisplayKey || 'ALL'); showToast('Wallpaper applied!'); }
      else if (e.key === ' ') { e.preventDefault(); selectedId = item.id; renderAll(); }
    };
    const thumbURL = presetThumbURL(item);
    const isGIF = item.kind === 'gif' && Boolean(thumbURL);
    const isVideo = item.kind === 'video' && Boolean(item.resolvedURL);
    const initialSrc = isGIF ? (staticGIFThumbCache.get(thumbURL) || thumbURL) : thumbURL;
    const thumb = isVideo
      ? `<video src="${escapeHTML(item.resolvedURL)}" muted loop playsinline preload="metadata"></video>`
      : (thumbURL
        ? `<img src="${escapeHTML(initialSrc)}" decoding="async" ${isGIF ? `data-orig="${escapeHTML(thumbURL)}"` : ''} alt="">`
        : `<div class="web-ph" style="text-align:center;color:var(--muted);font-size:11px;padding:12px">🌐<br>${escapeHTML(item.isBundledPreset ? 'Live Shader Preset' : item.title)}</div>`);
    const badgeLabel = item.kind === 'video' ? 'MP4' : (item.kind === 'image' ? 'IMG' : item.kind.toUpperCase());
    card.innerHTML = `
      <div class="card-thumb">
        ${thumb}
        <div class="card-badges">
          <span class="badge ${item.kind}">${badgeLabel}</span>
          ${item.isBundledPreset ? '<span class="badge">PRESET</span>' : ''}
          ${isAct ? '<span class="badge live">ACTIVE</span>' : ''}
        </div>
      </div>
      <div class="card-foot">
        <div style="min-width:0">
          <div class="card-title">${escapeHTML(item.title)}</div>
          <div class="card-sub">${escapeHTML(item.isBundledPreset ? 'Built-in' : item.source)}</div>
        </div>
        <button class="fav-btn ${item.isFavorite ? 'on' : ''}">${item.isFavorite ? '♥' : '♡'}</button>
      </div>
    `;
    card.querySelector('.fav-btn').onclick = (e) => {
      e.stopPropagation();
      window.driftwall.toggleFavorite(item.id);
    };
    if (isGIF) {
      const imgEl = card.querySelector('img');
      if (imgEl && !staticGIFThumbCache.has(thumbURL)) getStaticGIFThumb(thumbURL, imgEl);
      card.onmouseenter = () => {
        if (!imgEl) return;
        imgEl.dataset.animating = '1';
        if (imgEl.src !== thumbURL) imgEl.src = thumbURL;
      };
      card.onmouseleave = () => {
        if (!imgEl) return;
        imgEl.dataset.animating = '0';
        const s = staticGIFThumbCache.get(thumbURL);
        if (s) imgEl.src = s;
      };
    } else if (isVideo) {
      const vidEl = card.querySelector('video');
      card.onmouseenter = () => { if (vidEl) vidEl.play().catch(() => {}); };
      card.onmouseleave = () => { if (vidEl) { vidEl.pause(); vidEl.currentTime = 0; } };
    }
    card.onclick = () => { selectedId = item.id; scheduleRender(); };
    card.ondblclick = () => {
      selectedId = item.id;
      window.driftwall.applyWallpaper(item.id, state.settings.lastSelectedDisplayKey || 'ALL');
      showToast(`Applied "${item.title}"`);
    };
    grid.appendChild(card);
  }
}

function renderInspector(active) {
  const item = selectedItem();
  if (!item) {
    $('insp-empty').classList.remove('hidden');
    $('insp-body').classList.add('hidden');
    return;
  }
  $('insp-empty').classList.add('hidden');
  $('insp-body').classList.remove('hidden');

  const pv = $('insp-preview');
  const wantKey = `${item.id}:${item.resolvedURL}`;
  if (pv.dataset.key !== wantKey) {
    pv.dataset.key = wantKey;
    if (item.kind === 'video' && item.resolvedURL) {
      pv.innerHTML = `<video src="${escapeHTML(item.resolvedURL)}" autoplay loop muted playsinline></video>`;
    } else if ((item.kind === 'gif' || item.kind === 'image') && item.resolvedURL) {
      pv.innerHTML = `<img src="${escapeHTML(item.resolvedURL)}" decoding="async" alt="">`;
    } else {
      pv.innerHTML = item.resolvedURL ? `<iframe src="${escapeHTML(item.resolvedURL)}" sandbox="allow-scripts allow-same-origin"></iframe>` : '';
    }
  }

  $('insp-title').value = item.title;
  $('insp-fav').textContent = item.isFavorite ? '♥' : '♡';
  $('insp-apply').textContent = (active && active.id === item.id) ? 'Re-Apply' : 'Set as Wallpaper';

  const adj = item.adjustments || {};
  const saveAdj = (patch) => {
    const updated = state.items.map(i => i.id === item.id ? { ...i, adjustments: { ...i.adjustments, ...patch } } : i);
    window.driftwall.saveItems(updated.map(({ resolvedURL, ...rest }) => rest));
  };

  // Adjust tab
  const ta = $('tab-adjust');
  ta.innerHTML = '';
  if (item.kind !== 'web') {
    if (item.kind === 'video') {
      ta.appendChild(makeSlider('Playback Speed', adj.playbackSpeed ?? 1, 0.25, 3, 0.05, v => `${v.toFixed(2)}×`, v => saveAdj({ playbackSpeed: v })));
    }
    ta.appendChild(makeSelect('Fit Mode', adj.fitMode || 'fill', [['fill', 'Fill'], ['fit', 'Fit'], ['stretch', 'Stretch'], ['center', 'Center']], v => saveAdj({ fitMode: v })));
    ta.appendChild(makeSlider('Zoom', adj.zoom ?? 1, 0.5, 2.5, 0.05, v => `${Math.round(v * 100)}%`, v => saveAdj({ zoom: v })));
    ta.appendChild(makeSlider('Offset X', adj.offsetX ?? 0, -1, 1, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ offsetX: v })));
    ta.appendChild(makeSlider('Offset Y', adj.offsetY ?? 0, -1, 1, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ offsetY: v })));
  } else {
    ta.appendChild(makeToggle('Interactive Desktop', Boolean(adj.interactiveMode), v => saveAdj({ interactiveMode: v })));
    ta.appendChild(makeToggle('Hide Scrollbars', adj.hideScrollbars !== false, v => saveAdj({ hideScrollbars: v })));
    ta.appendChild(makeToggle('Mute Page Audio', adj.muteAudio !== false, v => saveAdj({ muteAudio: v })));
    ta.appendChild(makeSlider('Page Zoom', adj.webZoom ?? 1, 0.4, 2.5, 0.05, v => `${Math.round(v * 100)}%`, v => saveAdj({ webZoom: v })));
    ta.appendChild(makeSelect('Auto Refresh', String(adj.autoRefreshSeconds || 0), [['0', 'Off'], ['30', '30 sec'], ['60', '1 min'], ['300', '5 min'], ['900', '15 min']], v => saveAdj({ autoRefreshSeconds: Number(v) })));
  }
  ta.appendChild(makeToggle('Flip Horizontal', Boolean(adj.flipHorizontal), v => saveAdj({ flipHorizontal: v })));
  ta.appendChild(makeToggle('Flip Vertical', Boolean(adj.flipVertical), v => saveAdj({ flipVertical: v })));

  // Visuals tab
  const tv = $('tab-visuals');
  tv.innerHTML = '';
  tv.appendChild(makeSlider('Brightness', adj.brightness ?? 0, -0.5, 0.5, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ brightness: v })));
  tv.appendChild(makeSlider('Contrast', adj.contrast ?? 1, 0.5, 1.8, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ contrast: v })));
  tv.appendChild(makeSlider('Saturation', adj.saturation ?? 1, 0, 2, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ saturation: v })));
  tv.appendChild(makeSlider('Hue Rotate', adj.hueRotation ?? 0, -180, 180, 1, v => `${Math.round(v)}°`, v => saveAdj({ hueRotation: v })));
  tv.appendChild(makeSlider('Blur', adj.blurRadius ?? 0, 0, 24, 0.5, v => `${v}px`, v => saveAdj({ blurRadius: v })));
  tv.appendChild(makeSlider('Opacity', adj.opacity ?? 1, 0.1, 1, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ opacity: v })));
  tv.appendChild(makeSlider('Vignette', adj.vignette ?? 0, 0, 1, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ vignette: v })));
  tv.appendChild(makeSlider('Tint Strength', adj.tintStrength ?? 0, 0, 0.65, 0.02, v => `${Math.round(v * 100)}%`, v => saveAdj({ tintStrength: v })));

  // Source tab
  const ts = $('tab-source');
  ts.innerHTML = '';
  if (item.kind === 'web') {
    const f = document.createElement('label');
    f.className = 'field';
    f.textContent = 'Website URL';
    const inp = document.createElement('input');
    inp.value = item.source;
    const btn = document.createElement('button');
    btn.className = 'btn primary';
    btn.textContent = 'Apply URL';
    btn.onclick = () => {
      const updated = state.items.map(i => i.id === item.id ? { ...i, source: inp.value.trim(), isBundledPreset: false, isLocalFile: false } : i);
      window.driftwall.saveItems(updated.map(({ resolvedURL, ...rest }) => rest));
      showToast('Updated URL');
    };
    f.appendChild(inp);
    ts.appendChild(f);
    if (!item.isBundledPreset) ts.appendChild(btn);

    const cssF = document.createElement('label');
    cssF.className = 'field';
    cssF.textContent = 'Custom CSS Injection';
    const cssBox = document.createElement('textarea');
    cssBox.rows = 4;
    cssBox.value = adj.customCSS || '';
    cssBox.onchange = () => saveAdj({ customCSS: cssBox.value });
    cssF.appendChild(cssBox);
    ts.appendChild(cssF);
  } else {
    const kindLabel = item.kind === 'video' ? 'Local Video' : (item.kind === 'image' ? 'Local Image' : 'Local GIF');
    const info = document.createElement('div');
    info.className = 'muted small';
    info.textContent = item.isBundledPreset ? `Built-in preset: ${item.source}` : `${kindLabel}: ${item.source}`;
    ts.appendChild(info);
    if (Array.isArray(item.dominantColors) && item.dominantColors.length) {
      const palRow = document.createElement('div');
      palRow.style.cssText = 'display:flex;gap:5px;align-items:center';
      palRow.innerHTML = '<span class="muted small">Palette:</span>' + item.dominantColors.slice(0, 5).map(h => `<span title="${escapeHTML(h)}" style="width:12px;height:12px;border-radius:50%;background:${escapeHTML(h)};border:1px solid rgba(255,255,255,0.28);display:inline-block"></span>`).join('');
      ts.appendChild(palRow);
    }
    if (item.isLocalFile) {
      const rv = document.createElement('button');
      rv.className = 'btn secondary';
      rv.textContent = 'Show in Folder';
      rv.onclick = () => window.driftwall.revealItem(item.id);
      ts.appendChild(rv);
    }
  }
}

function makeSlider(label, val, min, max, step, fmt, onChange) {
  const wrap = document.createElement('label');
  wrap.className = 'field';
  const row = document.createElement('div');
  row.className = 'row';
  const name = document.createElement('span');
  name.textContent = label;
  const readout = document.createElement('span');
  readout.textContent = fmt(val);
  readout.style.color = 'var(--accent)';
  row.append(name, readout);
  const inp = document.createElement('input');
  inp.type = 'range';
  inp.min = min; inp.max = max; inp.step = step; inp.value = val;
  inp.oninput = () => { readout.textContent = fmt(Number(inp.value)); };
  inp.onchange = () => onChange(Number(inp.value));
  wrap.append(row, inp);
  return wrap;
}

function makeToggle(label, checked, onChange) {
  const row = document.createElement('label');
  row.className = 'field-row';
  const sp = document.createElement('span');
  sp.textContent = label;
  const chk = document.createElement('input');
  chk.type = 'checkbox';
  chk.checked = checked;
  chk.onchange = () => onChange(chk.checked);
  row.append(sp, chk);
  return row;
}

function makeSelect(label, val, options, onChange) {
  const wrap = document.createElement('label');
  wrap.className = 'field';
  wrap.textContent = label;
  const sel = document.createElement('select');
  for (const [v, t] of options) {
    const o = document.createElement('option');
    o.value = v; o.textContent = t;
    if (String(val) === String(v)) o.selected = true;
    sel.appendChild(o);
  }
  sel.onchange = () => onChange(sel.value);
  wrap.appendChild(sel);
  return wrap;
}

// MARK: - Community

async function syncCommunity() {
  $('comm-status').textContent = state.settings.communityAPIBaseURL ? 'Syncing live community…' : 'Syncing public catalog…';
  const res = await window.driftwall.fetchCommunity();
  if (res.ok) {
    communityItems = res.items || [];
    const src = res.direct ? 'Direct API' : 'Public Catalog';
    $('comm-status').textContent = `${communityItems.length} wallpapers • ${src}${res.cached ? ' (cached)' : ' • Synced'}`;
    renderAll();
  } else {
    $('comm-status').textContent = `Sync failed: ${res.error}`;
  }
}

const EXPLICIT_TERMS = ['nsfw', 'r18', 'r-18', 'nude', 'nudes', 'nudity', 'naked', 'porn', 'porno', 'pornography', 'hentai', 'xxx', 'erotic', 'explicit', 'lewd', 'ecchi', 'fetish', 'boobs', 'breasts', 'genital', 'lingerie', 'onlyfans', 'sex', 'sexual', 'topless'];
let commRatingFilter = 'safe';

function isCommunityMature(item) {
  if (!item) return false;
  if (item.ageRating === '18+' || item.ageRating === 'mature18') return true;
  return (item.tags || []).some(t => ['18+', 'nsfw', 'r18', 'r-18', 'explicit'].includes(String(t).toLowerCase()));
}

async function scanUploadSafety(file, title, desc, tags) {
  const reasons = [];
  const text = `${title} ${desc} ${tags.join(' ')}`.toLowerCase();
  const hits = EXPLICIT_TERMS.filter(term => {
    const esc = term.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return new RegExp(`(?<![a-z0-9])${esc}(?![a-z0-9])`, 'i').test(text);
  });
  if (hits.length) reasons.push(`Potential explicit/18+ keywords detected (${hits.slice(0, 3).join(', ')})`);
  if (text.includes('18+')) reasons.push('Submission details explicitly reference 18+ content');
  if (file) {
    try {
      const bmp = await createImageBitmap(file);
      const w = 96, h = 64;
      const cv = document.createElement('canvas');
      cv.width = w; cv.height = h;
      const ctx = cv.getContext('2d');
      ctx.drawImage(bmp, 0, 0, w, h);
      const data = ctx.getImageData(0, 0, w, h).data;
      let total = 0, skin = 0, cTotal = 0, cSkin = 0;
      const cx0 = Math.floor(w / 5), cx1 = w - cx0, cy0 = Math.floor(h / 5), cy1 = h - cy0;
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const i = (y * w + x) * 4;
          if (data[i + 3] < 20) continue;
          const r = data[i], g = data[i + 1], b = data[i + 2];
          const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
          const sat = mx > 0 ? (mx - mn) / mx : 0;
          const yv = 0.299 * r + 0.587 * g + 0.114 * b;
          const cb = 128 - 0.168736 * r - 0.331264 * g + 0.5 * b;
          const cr = 128 + 0.5 * r - 0.418688 * g - 0.081312 * b;
          const isSkin = yv >= 58 && yv <= 238 && sat >= 0.18 && sat <= 0.78 && cb >= 77 && cb <= 127 && cr >= 133 && cr <= 173 && r > g && r > b;
          total++; if (isSkin) skin++;
          if (x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1) { cTotal++; if (isSkin) cSkin++; }
        }
      }
      const overall = total ? skin / total : 0;
      const center = cTotal ? cSkin / cTotal : 0;
      if (center >= 0.42 || overall >= 0.36) {
        reasons.push(`High skin-tone visual concentration detected (${Math.round(Math.max(overall, center) * 100)}%)`);
      }
      if (bmp.close) bmp.close();
    } catch {}
  }
  return { isFlagged: reasons.length > 0, reasons };
}

const NAMED_COLORS = {
  red: '#E63946', rose: '#F472B6', pink: '#FF5E99', orange: '#FE8019', warm: '#F59E0B',
  yellow: '#FACC15', gold: '#FABD2F', green: '#22C55E', teal: '#14B8A6', cyan: '#00D4FF',
  cool: '#38BDF8', blue: '#3B82F6', purple: '#9333EA', violet: '#7C3AED', lavender: '#CBA6F7',
  black: '#0B0E14', dark: '#111620', gray: '#6B7280', grey: '#6B7280', white: '#F5F7FA', light: '#EFF1F5'
};
const COLOR_SWATCHES = [['Cyan','#00D4FF'],['Blue','#3B82F6'],['Purple','#9333EA'],['Pink','#FF5E99'],['Orange','#FE8019'],['Green','#22C55E'],['Dark','#111620'],['Light','#EFF1F5']];
let commColorHex = null;
let commColorTolerance = 145;
let commMotion = 'all';
let commFormat = 'any';
let commRes = 'any';

function hexToRGB(hex) {
  const c = String(hex || '').replace(/[^0-9a-f]/gi, '');
  if (c.length !== 6 && c.length !== 3) return null;
  const f = c.length === 3 ? c.split('').map(x => x + x).join('') : c;
  const n = parseInt(f, 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
function colorDist(a, b) {
  const rm = (a[0] + b[0]) * 0.5, dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2];
  return Math.sqrt((2 + rm / 256) * dr * dr + 4 * dg * dg + (2 + (255 - rm) / 256) * db * db);
}
function resolveColorQuery(q) {
  if (!q) return null;
  if (NAMED_COLORS[q]) return NAMED_COLORS[q];
  if (/^#?[0-9a-f]{3}([0-9a-f]{3})?$/i.test(q)) return q.startsWith('#') ? q : '#' + q;
  return null;
}
function matchesColorPalette(targetHex, palette, tol) {
  const t = hexToRGB(targetHex);
  if (!t || !Array.isArray(palette) || !palette.length) return false;
  return palette.some(h => { const rgb = hexToRGB(h); return rgb && colorDist(t, rgb) <= tol; });
}
async function extractColorsFromFile(file) {
  if (!file) return [];
  try {
    const bmp = await createImageBitmap(file);
    const w = 64, h = 48, cv = document.createElement('canvas');
    cv.width = w; cv.height = h;
    const ctx = cv.getContext('2d');
    ctx.drawImage(bmp, 0, 0, w, h);
    const d = ctx.getImageData(0, 0, w, h).data;
    const buckets = new Map();
    for (let i = 0; i < d.length; i += 4) {
      if (d[i + 3] < 32) continue;
      const r = d[i], g = d[i + 1], b = d[i + 2];
      const k = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      const mx = Math.max(r, g, b), mn = Math.min(r, g, b), sat = mx ? (mx - mn) / mx : 0;
      const wt = 1 + sat * 1.4;
      const cur = buckets.get(k) || { r: 0, g: 0, b: 0, w: 0 };
      cur.r += r * wt; cur.g += g * wt; cur.b += b * wt; cur.w += wt;
      buckets.set(k, cur);
    }
    const sorted = Array.from(buckets.values()).sort((a, b) => b.w - a.w);
    const out = [];
    for (const bk of sorted) {
      const rgb = [bk.r / bk.w, bk.g / bk.w, bk.b / bk.w];
      if (!out.some(p => colorDist(rgb, p) < 42)) {
        out.push(rgb);
        if (out.length >= 5) break;
      }
    }
    if (bmp.close) bmp.close();
    return out.map(([r, g, b]) => '#' + [r, g, b].map(v => Math.round(v).toString(16).padStart(2, '0')).join('').toUpperCase());
  } catch { return []; }
}

function renderCommunity() {
  const tagsWrap = $('comm-tags');
  const colorsWrap = $('comm-colors');
  const advWrap = $('comm-advanced');
  const grid = $('comm-grid');
  const ratingSel = $('comm-rating');
  const motionSel = $('comm-motion');
  if (!tagsWrap || !grid) return;

  const allowMature = Boolean(state.settings.showMatureContent);
  if (ratingSel) {
    const opts = allowMature
      ? [['safe', 'All Ages'], ['all', 'All Ratings'], ['mature', '18+ Only']]
      : [['safe', 'All Ages']];
    if (!allowMature) commRatingFilter = 'safe';
    ratingSel.innerHTML = opts.map(([v, l]) => `<option value="${v}" ${commRatingFilter === v ? 'selected' : ''}>${l}</option>`).join('');
  }
  if (motionSel) motionSel.value = commMotion;

  if (colorsWrap) {
    colorsWrap.innerHTML = `<button class="tag-pill${!commColorHex ? ' active' : ''}" data-c="">Any Color</button>` +
      COLOR_SWATCHES.map(([n, h]) => `<button class="tag-pill${commColorHex === h ? ' active' : ''}" data-c="${h}" style="display:inline-flex;align-items:center;gap:5px"><span style="width:9px;height:9px;border-radius:50%;background:${h};border:1px solid var(--border-strong);display:inline-block"></span>${n}</button>`).join('');
    colorsWrap.querySelectorAll('[data-c]').forEach(btn => {
      btn.onclick = () => { commColorHex = btn.dataset.c || null; renderCommunity(); };
    });
  }

  if (advWrap) {
    const showAdv = Boolean(state.settings.showAdvancedSearch);
    advWrap.classList.toggle('hidden', !showAdv);
    if (showAdv) {
      advWrap.innerHTML = `
        <select id="adv-fmt" class="select" aria-label="Format">
          <option value="any" ${commFormat === 'any' ? 'selected' : ''}>Any Format</option>
          <option value="gif" ${commFormat === 'gif' ? 'selected' : ''}>GIF</option>
          <option value="video" ${commFormat === 'video' ? 'selected' : ''}>MP4 / Video</option>
          <option value="image" ${commFormat === 'image' ? 'selected' : ''}>PNG / JPG / WebP</option>
        </select>
        <select id="adv-res" class="select" aria-label="Resolution">
          <option value="any" ${commRes === 'any' ? 'selected' : ''}>Any Size</option>
          <option value="1080p" ${commRes === '1080p' ? 'selected' : ''}>1080p+</option>
          <option value="1440p" ${commRes === '1440p' ? 'selected' : ''}>1440p+</option>
          <option value="4k" ${commRes === '4k' ? 'selected' : ''}>4K+</option>
          <option value="ultrawide" ${commRes === 'ultrawide' ? 'selected' : ''}>Ultrawide (21:9+)</option>
          <option value="portrait" ${commRes === 'portrait' ? 'selected' : ''}>Portrait</option>
        </select>
        <label class="small muted" style="display:flex;align-items:center;gap:6px">Color Match <input id="adv-tol" type="range" min="35" max="220" value="${commColorTolerance}" style="width:90px"></label>
      `;
      $('adv-fmt').onchange = () => { commFormat = $('adv-fmt').value; renderCommunity(); };
      $('adv-res').onchange = () => { commRes = $('adv-res').value; renderCommunity(); };
      $('adv-tol').oninput = () => { commColorTolerance = Number($('adv-tol').value) || 145; renderCommunity(); };
    }
  }

  const base = communityItems.filter(i => {
    const mature = isCommunityMature(i);
    if (!allowMature) return !mature;
    if (commRatingFilter === 'safe') return !mature;
    if (commRatingFilter === 'mature') return mature;
    return true;
  });
  const tags = ['All', ...Array.from(new Set(base.flatMap(i => i.tags || []))).sort()];
  tagsWrap.innerHTML = '';
  for (const t of tags) {
    const b = document.createElement('button');
    b.className = 'tag-pill' + (commTag === t ? ' active' : '');
    b.textContent = t === 'All' ? 'All' : `#${t}`;
    b.onclick = () => { commTag = t; renderCommunity(); };
    tagsWrap.appendChild(b);
  }
  const q = ($('comm-search')?.value || '').trim().toLowerCase();
  const qColor = resolveColorQuery(q);
  const activeColor = commColorHex || qColor;
  const filtered = base.filter(i => {
    if (commTag !== 'All' && !(i.tags || []).includes(commTag)) return false;
    if (commMotion === 'animated' && i.kind === 'image') return false;
    if (commMotion === 'still' && i.kind !== 'image') return false;
    if (state.settings.showAdvancedSearch) {
      if (commFormat !== 'any' && i.kind !== commFormat) return false;
      if (commRes !== 'any') {
        const w = i.width || 0, h = i.height || 0;
        if (commRes === '1080p' && (w < 1920 || h < 1080)) return false;
        if (commRes === '1440p' && (w < 2560 || h < 1440)) return false;
        if (commRes === '4k' && (w < 3840 || h < 2160)) return false;
        if (commRes === 'ultrawide' && (!h || w / h < 2.1)) return false;
        if (commRes === 'portrait' && h <= w) return false;
      }
    }
    if (activeColor && !matchesColorPalette(activeColor, i.dominantColors || [], commColorTolerance)) return false;
    if (q && !(qColor && matchesColorPalette(qColor, i.dominantColors || [], commColorTolerance))) {
      if (!`${i.title} ${i.author} ${(i.tags || []).join(' ')}`.toLowerCase().includes(q)) return false;
    }
    return true;
  });
  grid.innerHTML = '';
  for (const item of filtered) {
    const installed = state.items.some(l => (l.tags || []).includes(`community:${item.id}`));
    const mature = isCommunityMature(item);
    const swatches = (item.dominantColors || []).slice(0, 5).map(h => `<button data-hex="${h}" title="Colors close to ${h}" style="width:11px;height:11px;border-radius:50%;border:1px solid rgba(255,255,255,0.28);background:${h};cursor:pointer;padding:0"></button>`).join('');
    const card = document.createElement('div');
    card.className = 'card' + (installed ? ' active' : '');
    const commThumb = (item.kind === 'video' && !item.thumbnailURL)
      ? `<video src="${escapeHTML(item.url)}" muted loop playsinline preload="metadata"></video>`
      : `<img src="${escapeHTML(item.thumbnailURL || item.url)}" decoding="async" alt="">`;
    const commBadge = item.kind === 'video' ? 'MP4' : (item.kind === 'image' ? 'IMG' : String(item.kind || 'gif').toUpperCase());
    card.innerHTML = `
      <div class="card-thumb">
        ${commThumb}
        <div class="card-badges">
          <span class="badge ${item.kind}">${commBadge}</span>
          ${mature ? '<span class="badge" style="background:var(--danger);color:#fff;border:0">18+</span>' : ''}
          ${installed ? '<span class="badge live">INSTALLED</span>' : ''}
        </div>
      </div>
      <div class="card-foot" style="flex-direction:column;align-items:stretch">
        <div>
          <div class="card-title">${escapeHTML(item.title)}</div>
          <div class="card-sub" style="color:var(--accent)">by ${escapeHTML(item.author || 'Community')}</div>
        </div>
        ${swatches ? `<div style="display:flex;gap:4px">${swatches}</div>` : ''}
        <button class="btn primary full install-btn">${installed ? 'Re-Apply' : 'Install & Apply'}</button>
      </div>
    `;
    card.querySelectorAll('[data-hex]').forEach(btn => {
      btn.onclick = (e) => { e.stopPropagation(); commColorHex = commColorHex === btn.dataset.hex ? null : btn.dataset.hex; renderCommunity(); };
    });
    card.querySelector('.install-btn').onclick = async () => {
      const btn = card.querySelector('.install-btn');
      btn.textContent = 'Installing…';
      btn.disabled = true;
      try {
        await window.driftwall.installCommunity(item);
        showToast(`Installed "${item.title}"`);
      } catch (e) {
        showToast(`Failed: ${e.message}`);
      } finally {
        btn.disabled = false;
      }
    };
    grid.appendChild(card);
  }
}

// MARK: - Design Studio

function initStudio() {
  const row = $('studio-effects');
  row.innerHTML = '';
  for (const [id, label] of STUDIO_EFFECTS) {
    const b = document.createElement('button');
    b.className = 'effect-chip' + (studioEffect === id ? ' active' : '');
    b.textContent = label;
    b.onclick = () => {
      studioEffect = id;
      Array.from(row.children).forEach((el, idx) => el.classList.toggle('active', STUDIO_EFFECTS[idx][0] === id));
    };
    row.appendChild(b);
  }

  $('studio-add-images').onclick = () => $('studio-file-input').click();
  $('studio-file-input').onchange = async (e) => {
    const files = Array.from(e.target.files || []);
    for (const file of files) {
      const url = URL.createObjectURL(file);
      const img = new Image();
      await new Promise(res => { img.onload = res; img.src = url; });
      studioImages.push(img);
    }
    if (studioImages.length > 0) {
      $('studio-empty').classList.add('hidden');
      if (studioImages.length > 1 && studioEffect === 'kenBurns') studioEffect = 'slideshow';
      if (window.__startStudioLoop) window.__startStudioLoop();
    }
  };

  $('studio-dur').oninput = () => $('studio-dur-val').textContent = `${Number($('studio-dur').value).toFixed(1)}s`;
  $('studio-int').oninput = () => $('studio-int-val').textContent = `${Math.round(Number($('studio-int').value) * 100)}%`;
  $('studio-vig').oninput = () => $('studio-vig-val').textContent = `${Math.round(Number($('studio-vig').value) * 100)}%`;

  const studioTick = (now) => {
    studioRAF = null;
    if (section !== 'studio' || document.hidden || studioImages.length === 0) return;
    if (now - studioLastFrame >= 80) {
      studioLastFrame = now;
      const dur = Number($('studio-dur').value) || 3;
      studioProgress = (studioProgress + (1 / 12) / dur) % 1;
      drawStudioFrame($('studio-canvas'), studioProgress);
    }
    studioRAF = requestAnimationFrame(studioTick);
  };
  window.__startStudioLoop = () => {
    if (studioRAF === null && section === 'studio' && studioImages.length > 0 && !document.hidden) {
      studioRAF = requestAnimationFrame(studioTick);
    }
  };
  window.__stopStudioLoop = () => {
    if (studioRAF !== null) { cancelAnimationFrame(studioRAF); studioRAF = null; }
  };

  $('studio-export').onclick = async () => {
    if (studioImages.length === 0) return showToast('Add an image first');
    const [rw, rh] = $('studio-res').value.split('x').map(Number);
    const fps = Number($('studio-fps').value) || 15;
    const dur = Number($('studio-dur').value) || 3;
    const count = Math.max(12, Math.round(fps * dur));
    const off = document.createElement('canvas');
    off.width = rw; off.height = rh;
    const offCtx = off.getContext('2d');
    const enc = window.DriftWallGIF.createGIFEncoder(rw, rh);
    const prog = $('studio-progress');
    prog.classList.remove('hidden');

    for (let i = 0; i < count; i++) {
      drawStudioFrame(off, i / count);
      const data = offCtx.getImageData(0, 0, rw, rh).data;
      enc.addFrame(data, 1000 / fps);
      prog.textContent = `Encoding… ${Math.round(((i + 1) / count) * 100)}%`;
      await new Promise(r => setTimeout(r, 0));
    }

    const bytes = enc.finish();
    const title = $('studio-title').value.trim() || 'Custom GIF';
    const tags = $('studio-tags').value.split(',').map(s => s.trim().toLowerCase()).filter(Boolean);
    const created = await window.driftwall.importGIFBytes(title, bytes, tags);
    await window.driftwall.applyWallpaper(created.id, state.settings.lastSelectedDisplayKey || 'ALL');
    prog.classList.add('hidden');
    selectedId = created.id;
    switchSection('library');
    showToast(`Created & applied "${title}"`);
  };
}

function drawStudioFrame(canvas, u) {
  const ctx = canvas.getContext('2d');
  const w = canvas.width, h = canvas.height;
  const k = Number($('studio-int').value) || 0.55;
  const vig = Number($('studio-vig').value) || 0;
  const phase = u * Math.PI * 2;
  ctx.fillStyle = '#070a12';
  ctx.fillRect(0, 0, w, h);

  const drawCover = (img, zoom, ox, oy, alpha = 1) => {
    const scale = Math.max(w / img.width, h / img.height) * zoom;
    const dw = img.width * scale, dh = img.height * scale;
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.drawImage(img, (w - dw) / 2 + ox, (h - dh) / 2 + oy, dw, dh);
    ctx.restore();
  };

  if (studioEffect === 'slideshow' && studioImages.length > 1) {
    const scaled = u * studioImages.length;
    const a = Math.floor(scaled) % studioImages.length;
    const b = (a + 1) % studioImages.length;
    const local = scaled - Math.floor(scaled);
    const blend = local > 0.65 ? (local - 0.65) / 0.35 : 0;
    drawCover(studioImages[a], 1 + 0.03 * k, 0, 0, 1);
    if (blend > 0) drawCover(studioImages[b], 1 + 0.03 * k, 0, 0, blend);
  } else {
    const img = studioImages[0];
    let zoom = 1.04, ox = 0, oy = 0;
    if (studioEffect === 'kenBurns') {
      zoom = 1.04 + 0.08 * k * (0.5 - 0.5 * Math.cos(phase));
      ox = Math.sin(phase) * 0.035 * k * w;
      oy = Math.cos(phase) * 0.025 * k * h;
    } else if (studioEffect === 'pulse') {
      zoom = 1.02 + 0.09 * k * (0.5 + 0.5 * Math.sin(phase));
    } else if (studioEffect === 'parallax') {
      zoom = 1.06 + 0.04 * k;
      ox = Math.sin(phase) * 0.04 * k * w;
      oy = Math.sin(phase * 2) * 0.02 * k * h;
    }
    drawCover(img, zoom, ox, oy, 1);
  }

  if (studioEffect === 'shimmer') {
    ctx.save();
    ctx.globalCompositeOperation = 'screen';
    const g = ctx.createRadialGradient(w * (0.5 + 0.25 * Math.sin(phase)), h * 0.5, 0, w * 0.5, h * 0.5, w * 0.7);
    g.addColorStop(0, `hsla(${u * 360}, 80%, 60%, ${0.22 * k})`);
    g.addColorStop(1, 'transparent');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, w, h);
    ctx.restore();
  } else if (studioEffect === 'particles') {
    ctx.save();
    ctx.globalCompositeOperation = 'screen';
    for (let i = 0; i < 22; i++) {
      const x = ((i * 0.137) % 1) * w + Math.sin(phase + i) * 16;
      const y = (((i * 0.293 - u) % 1) + 1) % 1 * h;
      const r = 6 + (i % 5) * 4;
      ctx.fillStyle = `rgba(120, 230, 255, ${0.14 + 0.2 * k})`;
      ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
    }
    ctx.restore();
  } else if (studioEffect === 'rain') {
    ctx.strokeStyle = `rgba(205, 228, 255, ${0.2 + 0.25 * k})`;
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    for (let i = 0; i < 70; i++) {
      const x = ((i * 0.071) % 1) * w;
      const y = (((i * 0.193 + u * (1 + (i % 2))) % 1)) * h;
      ctx.moveTo(x, y); ctx.lineTo(x - 4, y + 18);
    }
    ctx.stroke();
  }

  if (vig > 0.01) {
    const g = ctx.createRadialGradient(w / 2, h / 2, Math.min(w, h) * 0.28, w / 2, h / 2, Math.max(w, h) * 0.72);
    g.addColorStop(0, 'transparent');
    g.addColorStop(1, `rgba(0,0,0,${vig * 0.8})`);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, w, h);
  }
}

// MARK: - Modals

function showModal(html, onBind) {
  $('modal-content').classList.remove('settings-modal');
  $('modal-content').innerHTML = html;
  $('modal-backdrop').classList.remove('hidden');
  onBind(() => {
    $('modal-content').classList.remove('settings-modal');
    $('modal-backdrop').classList.add('hidden');
  });
}

function escapeHTML(str) {
  return String(str || '').replace(/[&<>"']/g, m => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[m]));
}

function switchSection(target) {
  section = target;
  document.querySelectorAll('.nav-item[data-section]').forEach(b => b.classList.toggle('active', b.dataset.section === target));
  document.querySelectorAll('.section').forEach(s => s.classList.toggle('active', s.id === `section-${target}`));
  if (target === 'community' && communityItems.length === 0) syncCommunity();
  if (target === 'studio' && window.__startStudioLoop) window.__startStudioLoop();
  else if (window.__stopStudioLoop) window.__stopStudioLoop();
  scheduleRender();
}

// MARK: - Wire Controls

const DEFAULT_WIDGETS = ['playPause', 'mute'];
const WIDGET_DEFS = [
  { id: 'playPause', label: 'Play / Pause' },
  { id: 'mute', label: 'Mute Audio' },
  { id: 'fps', label: 'Refresh Rate (FPS)' },
  { id: 'next', label: 'Next Wallpaper' },
  { id: 'theme', label: 'Cycle Theme' },
  { id: 'syncTheme', label: 'Sync Presets to Theme' },
  { id: 'rotation', label: 'Playlist Cycle' },
  { id: 'enable', label: 'Enable / Disable Wallpaper' },
  { id: 'checkUpdate', label: 'Check for Updates' }
];
const BUILTIN_THEME_ORDER = ['obsidian', 'catppuccinMocha', 'catppuccinMacchiato', 'catppuccinFrappe', 'catppuccinLatte', 'gruvboxDark', 'nord', 'tokyoNight', 'dracula', 'rosePine'];

function activeWidgets() {
  const raw = Array.isArray(state.settings.sidebarWidgets) ? state.settings.sidebarWidgets : DEFAULT_WIDGETS;
  const known = new Set(WIDGET_DEFS.map(w => w.id));
  const seen = new Set();
  return raw.filter(id => known.has(id) && !seen.has(id) && seen.add(id));
}

function renderSidebarWidgets() {
  const host = $('sidebar-widgets');
  if (!host) return;
  const s = state.settings || {};
  const fpsMap = { eco: '15 FPS', balanced: '30 FPS', smooth: '60 FPS' };
  const list = activeWidgets();
  host.innerHTML = '';

  for (const id of list) {
    const b = document.createElement('button');
    b.className = 'widget-btn';
    if (id === 'playPause') {
      b.textContent = s.globalPaused ? '▶' : '⏸';
      b.title = s.globalPaused ? 'Resume Playback' : 'Pause Playback';
      if (s.globalPaused) b.classList.add('active');
      b.onclick = () => window.driftwall.togglePause();
    } else if (id === 'mute') {
      b.textContent = s.globalMuted ? '🔇' : '🔊';
      b.title = s.globalMuted ? 'Unmute Audio' : 'Mute Audio';
      b.onclick = () => window.driftwall.toggleMute();
    } else if (id === 'fps') {
      b.classList.add('fps');
      b.textContent = fpsMap[s.performanceProfile] || '30 FPS';
      b.title = 'Refresh Rate — Click to cycle';
      b.onclick = () => {
        const order = ['eco', 'balanced', 'smooth'];
        const next = order[(order.indexOf(s.performanceProfile || 'balanced') + 1) % order.length];
        window.driftwall.saveSettings({ performanceProfile: next });
        showToast(`Refresh Rate: ${fpsMap[next]}`);
      };
    } else if (id === 'next') {
      b.textContent = '⏭';
      b.title = 'Next Wallpaper';
      b.onclick = () => window.driftwall.rotateNext();
    } else if (id === 'theme') {
      b.textContent = '🎨';
      b.title = 'Cycle Theme';
      b.onclick = () => {
        const cur = s.selectedCustomThemeID ? -1 : BUILTIN_THEME_ORDER.indexOf(s.themeID || 'obsidian');
        const next = BUILTIN_THEME_ORDER[(cur + 1) % BUILTIN_THEME_ORDER.length];
        window.driftwall.saveSettings({ themeID: next, selectedCustomThemeID: null });
        showToast(`Theme: ${next}`);
      };
    } else if (id === 'syncTheme') {
      b.textContent = '✨';
      b.title = 'Toggle Preset Theme Sync';
      if (s.syncPresetsToTheme !== false) b.classList.add('active');
      b.onclick = () => window.driftwall.saveSettings({ syncPresetsToTheme: s.syncPresetsToTheme === false });
    } else if (id === 'rotation') {
      b.textContent = '🔁';
      b.title = 'Toggle Playlist Cycle';
      if (s.rotationEnabled) b.classList.add('active');
      b.onclick = () => window.driftwall.saveSettings({ rotationEnabled: !s.rotationEnabled });
    } else if (id === 'enable') {
      b.textContent = '⏻';
      b.title = s.isWallpaperEnabled !== false ? 'Disable Wallpaper' : 'Enable Wallpaper';
      if (s.isWallpaperEnabled !== false) b.classList.add('active');
      b.onclick = () => window.driftwall.saveSettings({ isWallpaperEnabled: s.isWallpaperEnabled === false });
    } else if (id === 'checkUpdate') {
      b.textContent = '↻';
      b.title = 'Check for Updates';
      b.onclick = async () => {
        const r = await window.driftwall.checkUpdates(true);
        showToast(r.available ? `Update v${r.info.version} available!` : (r.ok ? `Up to date (v${state.version})` : r.error));
      };
    }
    host.appendChild(b);
  }

  const addBtn = document.createElement('button');
  addBtn.className = 'widget-btn add';
  addBtn.textContent = '+';
  addBtn.title = 'Customize sidebar widgets';
  addBtn.onclick = openWidgetCustomizer;
  host.appendChild(addBtn);
}

function openWidgetCustomizer() {
  const renderModal = (close) => {
    const active = activeWidgets();
    const inactive = WIDGET_DEFS.filter(w => !active.includes(w.id));
    const activeRows = active.map((id, i) => {
      const def = WIDGET_DEFS.find(w => w.id === id);
      return `<div class="widget-row">
        <span>${escapeHTML(def ? def.label : id)}</span>
        <div class="spacer"></div>
        <button class="mini-btn" data-mv="${id}:-1" ${i === 0 ? 'disabled' : ''}>↑</button>
        <button class="mini-btn" data-mv="${id}:1" ${i === active.length - 1 ? 'disabled' : ''}>↓</button>
        <button class="mini-btn" data-rm="${id}">−</button>
      </div>`;
    }).join('');
    const availRows = inactive.map(w => `<div class="widget-row">
      <span class="muted">${escapeHTML(w.label)}</span>
      <div class="spacer"></div>
      <button class="mini-btn" data-add="${w.id}">+</button>
    </div>`).join('');

    $('modal-content').innerHTML = `
      <h3>Sidebar Widgets</h3>
      <p class="muted small">Settings always stays pinned on the right. Your layout is saved across updates.</p>
      <div class="nav-label">ACTIVE</div>
      <div style="display:flex;flex-direction:column;gap:5px">${activeRows || '<div class="muted small">No widgets active.</div>'}</div>
      ${inactive.length ? `<div class="nav-label" style="margin-top:10px">AVAILABLE</div><div style="display:flex;flex-direction:column;gap:5px">${availRows}</div>` : ''}
      <div class="row" style="margin-top:12px">
        <button class="btn secondary" id="w-reset">Reset Default</button>
        <div class="spacer"></div>
        <button class="btn primary" id="w-done">Done</button>
      </div>`;
    $('w-done').onclick = close;
    $('w-reset').onclick = async () => {
      await window.driftwall.saveSettings({ sidebarWidgets: [...DEFAULT_WIDGETS] });
      state.settings.sidebarWidgets = [...DEFAULT_WIDGETS];
      renderModal(close);
    };
    $('modal-content').querySelectorAll('[data-add]').forEach(el => {
      el.onclick = async () => {
        const next = [...active, el.dataset.add];
        await window.driftwall.saveSettings({ sidebarWidgets: next });
        state.settings.sidebarWidgets = next;
        renderModal(close);
      };
    });
    $('modal-content').querySelectorAll('[data-rm]').forEach(el => {
      el.onclick = async () => {
        const next = active.filter(id => id !== el.dataset.rm);
        await window.driftwall.saveSettings({ sidebarWidgets: next });
        state.settings.sidebarWidgets = next;
        renderModal(close);
      };
    });
    $('modal-content').querySelectorAll('[data-mv]').forEach(el => {
      el.onclick = async () => {
        const [id, delta] = el.dataset.mv.split(':');
        const next = [...active];
        const i = next.indexOf(id);
        const j = i + Number(delta);
        if (i >= 0 && j >= 0 && j < next.length) {
          [next[i], next[j]] = [next[j], next[i]];
          await window.driftwall.saveSettings({ sidebarWidgets: next });
          state.settings.sidebarWidgets = next;
          renderModal(close);
        }
      };
    });
  };
  showModal('<h3>Sidebar Widgets</h3>', renderModal);
}

function bindUI() {
  document.querySelectorAll('.nav-item[data-section]').forEach(b => b.onclick = () => switchSection(b.dataset.section));
  document.querySelectorAll('.nav-item[data-filter]').forEach(b => b.onclick = () => {
    filter = b.dataset.filter;
    document.querySelectorAll('.nav-item[data-filter]').forEach(x => x.classList.toggle('active', x === b));
    renderAll();
  });
  document.querySelectorAll('.tab').forEach(b => b.onclick = () => {
    activeTab = b.dataset.tab;
    document.querySelectorAll('.tab').forEach(x => x.classList.toggle('active', x === b));
    document.querySelectorAll('.tab-pane').forEach(p => p.classList.toggle('active', p.id === `tab-${activeTab}`));
  });

  $('search-input').oninput = () => {
    clearTimeout(searchDebounce);
    searchDebounce = setTimeout(scheduleRender, 90);
  };
  $('sort-select').onchange = () => scheduleRender();
  $('comm-search').oninput = () => {
    clearTimeout(commSearchDebounce);
    commSearchDebounce = setTimeout(renderCommunity, 90);
  };
  if ($('comm-rating')) $('comm-rating').onchange = () => { commRatingFilter = $('comm-rating').value; renderCommunity(); };
  if ($('comm-motion')) $('comm-motion').onchange = () => { commMotion = $('comm-motion').value; renderCommunity(); };
  $('btn-comm-sync').onclick = () => syncCommunity();
  if ($('btn-comm-review')) $('btn-comm-review').onclick = () => {
    let adminKey = '';
    const renderQueue = (close, itemsList = null, errMsg = '') => {
      if (!state.settings.communityAPIBaseURL) {
        $('modal-content').innerHTML = `
          <h3>Moderation Queue</h3>
          <p class="muted small">Connect your Community API URL in Settings → Community first to review flagged submissions inside the app.</p>
          <div class="row"><div class="spacer"></div><button class="btn primary" id="mq-close">Close</button></div>`;
        $('mq-close').onclick = close;
        return;
      }
      if (itemsList === null) {
        $('modal-content').innerHTML = `
          <h3>Moderation Queue</h3>
          <p class="muted small">Enter your Worker ADMIN_KEY (kept in memory only — never saved to disk).</p>
          <label class="field">Admin Key<input id="mq-key" type="password" value="${escapeHTML(adminKey)}" placeholder="ADMIN_KEY"></label>
          ${errMsg ? `<div class="small" style="color:var(--danger)">${escapeHTML(errMsg)}</div>` : ''}
          <div class="row"><div class="spacer"></div><button class="btn secondary" id="mq-close">Cancel</button><button class="btn primary" id="mq-load">Load Queue</button></div>`;
        $('mq-close').onclick = close;
        $('mq-load').onclick = async () => {
          adminKey = $('mq-key').value.trim();
          try {
            const list = await window.driftwall.pendingCommunity(adminKey);
            renderQueue(close, list);
          } catch (err) {
            renderQueue(close, null, err.message);
          }
        };
        return;
      }
      const rows = itemsList.length
        ? itemsList.map(it => `<div class="settings-card" style="padding:10px;gap:6px">
            <div class="row"><strong>${escapeHTML(it.title)}</strong><span class="badge ${it.kind}">${it.kind.toUpperCase()}</span></div>
            <div class="muted small">by ${escapeHTML(it.author || 'Community')}</div>
            ${(it.moderationReasons || []).length ? `<div class="small" style="color:var(--warning)">${it.moderationReasons.map(r => '• ' + escapeHTML(r)).join('<br>')}</div>` : ''}
            <div class="row">
              <button class="btn primary" data-act="approve:${escapeHTML(it.id)}">Approve</button>
              <button class="btn secondary" data-act="approve18:${escapeHTML(it.id)}">Approve 18+</button>
              <div class="spacer"></div>
              <button class="btn danger" data-act="reject:${escapeHTML(it.id)}">Reject</button>
            </div>
          </div>`).join('')
        : '<div class="muted small" style="padding:20px 0;text-align:center">All caught up — no pending submissions!</div>';
      $('modal-content').innerHTML = `
        <h3>Moderation Queue (${itemsList.length})</h3>
        <div style="max-height:320px;overflow-y:auto;display:flex;flex-direction:column;gap:8px">${rows}</div>
        <div class="row"><button class="btn secondary" id="mq-ref">Refresh</button><div class="spacer"></div><button class="btn primary" id="mq-close">Done</button></div>`;
      $('mq-close').onclick = close;
      $('mq-ref').onclick = async () => {
        try { renderQueue(close, await window.driftwall.pendingCommunity(adminKey)); }
        catch (err) { renderQueue(close, null, err.message); }
      };
      $('modal-content').querySelectorAll('[data-act]').forEach(btn => {
        btn.onclick = async () => {
          const [action, id] = btn.dataset.act.split(':');
          try {
            await window.driftwall.moderateCommunity(id, action, adminKey);
            const next = itemsList.filter(x => x.id !== id);
            renderQueue(close, next);
            if (action !== 'reject') syncCommunity();
          } catch (err) { showToast(err.message); }
        };
      });
    };
    showModal('<h3>Moderation Queue</h3>', (close) => renderQueue(close));
  };
  $('btn-comm-share').onclick = () => showModal(`
    <h3>Upload to Community</h3>
    <p class="muted small">Direct in-app upload up to 100 MB (GIF, MP4, MOV, WebM, PNG, JPG, WebP, HEIC).</p>
    ${!state.settings.communityAPIBaseURL ? `<div class="small" style="padding:9px;border-radius:8px;border:1px solid var(--accent-border);background:var(--card)"><strong>One-time setup:</strong> Open <strong>Settings → Community</strong> for the step-by-step Cloudflare Worker setup guide and API URL field.</div>` : ''}
    <label class="field">Title<input id="sh-title" placeholder="Aurora Loop"></label>
    <label class="field">Author<input id="sh-author" value="${escapeHTML(state.settings.authorName || '')}" placeholder="Your name or @handle"></label>
    <label class="field">Tags (comma separated)<input id="sh-tags" value="community"></label>
    <label class="field">Age Rating
      <select id="sh-rating">
        <option value="everyone">All Ages (SFW)</option>
        <option value="18+">18+ (Mature)</option>
      </select>
    </label>
    <label class="field">Choose File (up to 100 MB)<input id="sh-file" type="file" accept="image/*,video/*,.gif,.mp4,.mov,.m4v,.webm,.png,.jpg,.jpeg,.webp,.heic"></label>
    <div id="sh-meta" class="muted small"></div>
    <label class="field">Or Direct Media URL<input id="sh-url" placeholder="https://example.com/wallpaper.mp4"></label>
    <div id="sh-colors" class="row" style="justify-content:flex-start;gap:5px"></div>
    <div id="sh-err" class="small hidden" style="color:var(--danger)"></div>
    <div id="sh-warning" class="hidden" style="padding:10px;border-radius:10px;border:1px solid var(--warning);background:rgba(255,184,77,0.10);display:flex;flex-direction:column;gap:8px">
      <strong style="color:var(--warning)">Possible Mature / Explicit Content Detected</strong>
      <div id="sh-reasons" class="small"></div>
      <div class="muted small">On-device heuristic screening is a helper and not a guarantee. Choose how to proceed:</div>
      <button class="btn secondary full" id="sh-admin">Submit to Admin Review Queue</button>
      <button class="btn primary full" id="sh-18">Tag as 18+ & Publish Now</button>
      <button class="btn danger full" id="sh-abort">Do Not Upload</button>
    </div>
    <div class="row" id="sh-actions">
      <div class="spacer"></div>
      <button class="btn secondary" id="sh-cancel">Cancel</button>
      <button class="btn primary" id="sh-go" ${!state.settings.communityAPIBaseURL ? 'disabled' : ''}>Upload Live</button>
    </div>
  `, (close) => {
    let extractedPalette = [];
    $('sh-file').onchange = async () => {
      const f = $('sh-file').files?.[0];
      if (!f) return;
      if (!$('sh-title').value.trim()) $('sh-title').value = f.name.replace(/\.[^.]+$/, '');
      $('sh-meta').textContent = `${f.name} • ${(f.size / (1024 * 1024)).toFixed(1)} MB`;
      extractedPalette = await extractColorsFromFile(f);
      $('sh-colors').innerHTML = extractedPalette.map(h => `<span title="${h}" style="width:14px;height:14px;border-radius:50%;background:${h};border:1px solid rgba(255,255,255,0.3);display:inline-block"></span>`).join('');
    };
    const doUpload = async (rating, requestApproval, reasons = []) => {
      const btn = $('sh-go');
      const errEl = $('sh-err');
      errEl.classList.add('hidden');
      if (btn) { btn.disabled = true; btn.textContent = 'Uploading…'; }
      try {
        const title = $('sh-title').value.trim() || 'Community Wallpaper';
        const author = $('sh-author').value.trim() || 'Community';
        const tags = $('sh-tags').value.split(',').map(t => t.trim()).filter(Boolean);
        if (rating === '18+' && !tags.includes('18+')) tags.push('18+');
        const file = $('sh-file').files?.[0] || null;
        const directURL = $('sh-url').value.trim();
        const bytes = file ? new Uint8Array(await file.arrayBuffer()) : null;
        if (author && author !== state.settings.authorName) {
          await window.driftwall.saveSettings({ authorName: author });
        }
        const res = await window.driftwall.uploadCommunity({
          title, author, tags, ageRating: rating, requestApproval, safetyReasons: reasons,
          dominantColors: extractedPalette,
          fileName: file ? file.name : null,
          bytes,
          directURL: file ? null : directURL
        });
        showToast(res.status === 'pending' ? 'Sent to Review Queue!' : `Published "${title}" live!`);
        if (res.status !== 'pending') syncCommunity();
        close();
      } catch (err) {
        errEl.textContent = err.message || 'Upload failed.';
        errEl.classList.remove('hidden');
        if (btn) { btn.disabled = false; btn.textContent = 'Upload Live'; }
      }
    };
    $('sh-cancel').onclick = close;
    $('sh-abort').onclick = close;
    $('sh-go').onclick = async () => {
      const rating = $('sh-rating').value;
      const title = $('sh-title').value.trim();
      const tags = $('sh-tags').value.split(',').map(t => t.trim()).filter(Boolean);
      const file = $('sh-file').files?.[0] || null;
      if (rating === '18+') { await doUpload('18+', false); return; }
      const res = await scanUploadSafety(file, title, '', tags);
      if (res.isFlagged) {
        $('sh-reasons').innerHTML = res.reasons.map(r => `• ${escapeHTML(r)}`).join('<br>');
        $('sh-warning').classList.remove('hidden');
        $('sh-actions').classList.add('hidden');
        $('sh-admin').onclick = () => doUpload(rating, true, res.reasons);
        $('sh-18').onclick = () => doUpload('18+', false);
      } else {
        await doUpload('everyone', false);
      }
    };
  });

  $('hero-pause').onclick = () => window.driftwall.togglePause();
  if ($('brand-version')) $('brand-version').onclick = async () => {
    const r = await window.driftwall.checkUpdates(true);
    showToast(r.available ? `Update v${r.info.version} available!` : (r.ok ? `Up to date (v${state.version})` : r.error));
  };
  $('btn-next-wp').onclick = () => window.driftwall.rotateNext();
  $('hero-next').onclick = () => window.driftwall.rotateNext();
  $('chk-mirror').onchange = (e) => window.driftwall.saveSettings({ mirrorAllDisplays: e.target.checked });
  $('chk-rotate').onchange = (e) => window.driftwall.saveSettings({ rotationEnabled: e.target.checked });

  $('btn-import-gif').onclick = () => window.driftwall.importFilesDialog('gif');
  $('btn-import-html').onclick = () => window.driftwall.importFilesDialog('html');
  $('btn-add-web').onclick = () => showModal(`
    <h3>Add Website Wallpaper</h3>
    <label class="field">URL<input id="m-url" placeholder="https://earth.nullschool.net"></label>
    <label class="field">Title<input id="m-title" placeholder="Live Globe"></label>
    <label class="field-row"><span>Interactive Desktop Mode</span><input type="checkbox" id="m-int" checked></label>
    <div class="row"><button class="btn secondary" id="m-cancel">Cancel</button><button class="btn primary" id="m-ok">Add & Apply</button></div>
  `, (close) => {
    $('m-cancel').onclick = close;
    $('m-ok').onclick = async () => {
      try {
        const added = await window.driftwall.addWebsite({ url: $('m-url').value, title: $('m-title').value, interactive: $('m-int').checked });
        await window.driftwall.applyWallpaper(added.id, state.settings.lastSelectedDisplayKey || 'ALL');
        selectedId = added.id;
        close();
      } catch (e) { showToast(e.message); }
    };
  });
  $('btn-add-gif-url').onclick = () => showModal(`
    <h3>Import GIF from URL</h3>
    <label class="field">Direct GIF URL<input id="m-gurl" placeholder="https://example.com/loop.gif"></label>
    <label class="field">Title<input id="m-gtitle" placeholder="Neon Loop"></label>
    <div class="row"><button class="btn secondary" id="m-cancel">Cancel</button><button class="btn primary" id="m-ok">Download & Apply</button></div>
  `, (close) => {
    $('m-cancel').onclick = close;
    $('m-ok').onclick = async () => {
      $('m-ok').textContent = 'Downloading…';
      try {
        const added = await window.driftwall.importGIFURL($('m-gurl').value, $('m-gtitle').value);
        await window.driftwall.applyWallpaper(added.id, state.settings.lastSelectedDisplayKey || 'ALL');
        selectedId = added.id;
        close();
      } catch (e) { showToast(e.message); $('m-ok').textContent = 'Download & Apply'; }
    };
  });

  $('btn-settings').onclick = () => {
    const s = state.settings;
    const cats = [
      { id: 'appearance', label: 'Appearance', icon: '🎨', color: '#9B6BFF', kw: 'theme palette color catppuccin gruvbox nord tokyo dracula rose custom json sync preset' },
      { id: 'desktop', label: 'Desktop', icon: '🖥', color: '#4C7DFF', kw: 'background tray menu bar icon hide run keep running linux wayland x11' },
      { id: 'performance', label: 'Performance', icon: '⚡', color: '#FF9F38', kw: 'fps 15 30 60 eco balanced smooth battery gpu pause' },
      { id: 'accessibility', label: 'Accessibility', icon: '♿', color: '#007AFF', kw: 'reduce motion high contrast larger controls ui scale text readable' },
      { id: 'safety', label: 'Safety', icon: '🛡', color: '#FF453A', kw: 'safety age rating 18+ mature nsfw nudity explicit filter moderation adult' },
      { id: 'community', label: 'Community', icon: '👥', color: '#38BDF8', kw: 'community upload server api cloudflare worker r2 d1 wrangler setup guide direct moderation admin key catalog url sync' },
      { id: 'updates', label: 'Updates', icon: '↻', color: '#20C9B0', kw: 'update check version github releases auto' }
    ];
    let activeCat = 'appearance';
    let query = '';
    const draft = {
      themeVal: s.selectedCustomThemeID ? `custom:${s.selectedCustomThemeID}` : (s.themeID || 'obsidian'),
      syncPresetsToTheme: s.syncPresetsToTheme !== false,
      showAdvancedSearch: Boolean(s.showAdvancedSearch),
      performanceProfile: s.performanceProfile || 'balanced',
      keepRunningInTray: s.keepRunningInTray !== false,
      showMenuBarIcon: s.showMenuBarIcon !== false,
      showMatureContent: Boolean(s.showMatureContent),
      pauseOnBattery: Boolean(s.pauseOnBattery),
      autoCheckUpdates: s.autoCheckUpdates !== false,
      reduceMotion: Boolean(s.reduceMotion),
      highContrast: Boolean(s.highContrast),
      largerControls: Boolean(s.largerControls),
      uiScale: Number(s.uiScale || 1),
      communityCatalogURL: s.communityCatalogURL || '',
      communityAPIBaseURL: s.communityAPIBaseURL || ''
    };

    const sectionHTML = (catId) => {
      if (catId === 'appearance') return `
        <div class="settings-card">
          <label class="field">Theme
            <select id="s-theme">
              <option value="obsidian" ${draft.themeVal === 'obsidian' ? 'selected' : ''}>KinetiDesk Obsidian</option>
              <option value="catppuccinMocha" ${draft.themeVal === 'catppuccinMocha' ? 'selected' : ''}>Catppuccin Mocha</option>
              <option value="catppuccinMacchiato" ${draft.themeVal === 'catppuccinMacchiato' ? 'selected' : ''}>Catppuccin Macchiato</option>
              <option value="catppuccinFrappe" ${draft.themeVal === 'catppuccinFrappe' ? 'selected' : ''}>Catppuccin Frappé</option>
              <option value="catppuccinLatte" ${draft.themeVal === 'catppuccinLatte' ? 'selected' : ''}>Catppuccin Latte (Light)</option>
              <option value="gruvboxDark" ${draft.themeVal === 'gruvboxDark' ? 'selected' : ''}>Gruvbox Dark</option>
              <option value="nord" ${draft.themeVal === 'nord' ? 'selected' : ''}>Nord</option>
              <option value="tokyoNight" ${draft.themeVal === 'tokyoNight' ? 'selected' : ''}>Tokyo Night</option>
              <option value="dracula" ${draft.themeVal === 'dracula' ? 'selected' : ''}>Dracula</option>
              <option value="rosePine" ${draft.themeVal === 'rosePine' ? 'selected' : ''}>Rosé Pine</option>
              ${(s.customThemes || []).map(t => `<option value="custom:${escapeHTML(t.id)}" ${draft.themeVal === 'custom:' + t.id ? 'selected' : ''}>Custom: ${escapeHTML(t.name)}</option>`).join('')}
            </select>
          </label>
          <label class="field-row"><span>Sync Pre-Designed Wallpapers to Theme</span><input type="checkbox" id="s-sync-theme" ${draft.syncPresetsToTheme ? 'checked' : ''}></label>
          <label class="field-row"><span>Enable Advanced Search Filters</span><input type="checkbox" id="s-adv-search" ${draft.showAdvancedSearch ? 'checked' : ''}></label>
          <div class="row">
            <input type="file" id="s-theme-file" accept=".json" hidden>
            <button class="btn secondary full" id="s-import-theme">Import Custom Palette JSON…</button>
          </div>
        </div>`;
      if (catId === 'desktop') return `
        <div class="settings-card">
          <label class="field-row"><span>Keep Running in Background</span><input type="checkbox" id="s-tray" ${draft.keepRunningInTray ? 'checked' : ''}></label>
          <label class="field-row"><span>Show System Tray / Menu Bar Icon</span><input type="checkbox" id="s-show-tray" ${draft.showMenuBarIcon ? 'checked' : ''}></label>
          <div class="muted small">Turn off the tray icon to run silently in the background. Relaunch KinetiDesk anytime to reopen Studio.</div>
          ${state.linuxInfo ? `<div class="muted small" style="padding:6px 8px;border-radius:8px;background:var(--panel);border:1px solid var(--border)"><strong>Linux:</strong> ${escapeHTML(state.linuxInfo.prettyName)} • ${escapeHTML(state.linuxInfo.desktop)} (${escapeHTML(state.linuxInfo.sessionType)})</div>` : ''}
          ${state.winAttachStatus ? `<div class="muted small" style="padding:6px 8px;border-radius:8px;background:var(--panel);border:1px solid var(--border)"><strong>Windows Layer:</strong> ${escapeHTML(state.winAttachStatus)}</div>` : ''}
        </div>`;
      if (catId === 'performance') return `
        <div class="settings-card">
          <label class="field">Performance Mode
            <select id="s-perf">
              <option value="eco" ${draft.performanceProfile === 'eco' ? 'selected' : ''}>Eco (15 FPS)</option>
              <option value="balanced" ${draft.performanceProfile === 'balanced' ? 'selected' : ''}>Balanced (30 FPS)</option>
              <option value="smooth" ${draft.performanceProfile === 'smooth' ? 'selected' : ''}>Smooth (60 FPS)</option>
            </select>
          </label>
          <label class="field-row"><span>Pause on Battery</span><input type="checkbox" id="s-bat" ${draft.pauseOnBattery ? 'checked' : ''}></label>
        </div>`;
      if (catId === 'accessibility') return `
        <div class="settings-card">
          <label class="field-row"><span>Reduce Motion</span><input type="checkbox" id="s-reduce-motion" ${draft.reduceMotion ? 'checked' : ''}></label>
          <label class="field-row"><span>High Contrast Borders</span><input type="checkbox" id="s-high-contrast" ${draft.highContrast ? 'checked' : ''}></label>
          <label class="field-row"><span>Larger Controls</span><input type="checkbox" id="s-larger-controls" ${draft.largerControls ? 'checked' : ''}></label>
          <label class="field">UI Text Scale
            <select id="s-ui-scale">
              <option value="1" ${draft.uiScale === 1 ? 'selected' : ''}>Default (100%)</option>
              <option value="1.15" ${Math.abs(draft.uiScale - 1.15) < 0.02 ? 'selected' : ''}>Large (115%)</option>
              <option value="1.3" ${Math.abs(draft.uiScale - 1.3) < 0.02 ? 'selected' : ''}>Extra Large (130%)</option>
            </select>
          </label>
        </div>`;
      if (catId === 'safety') return `
        <div class="settings-card">
          <label class="field-row"><span>Show 18+ Community Wallpapers</span><input type="checkbox" id="s-mature" ${draft.showMatureContent ? 'checked' : ''}></label>
          <div class="muted small">When off (default), 18+ and NSFW-tagged wallpapers are hidden from the Community Hub. Uploads are automatically scanned before submission with options for admin approval, 18+ tagging, or cancelling.</div>
        </div>`;
      if (catId === 'community') return `
        <div class="settings-card">
          <label class="field">Community API URL (Direct In-App Uploads up to 100 MB)<input id="s-comm-api" placeholder="https://kinetidesk-community-api.<you>.workers.dev" value="${escapeHTML(draft.communityAPIBaseURL)}"></label>
          <div class="row">
            <button class="btn secondary" id="s-test-api">Test Connection</button>
          </div>
          <label class="field">Fallback Catalog URL (Read-Only)<input id="s-comm" value="${escapeHTML(draft.communityCatalogURL)}"></label>
        </div>
        <div class="settings-card">
          <strong style="font-size:12px">Setup Guide — Enable Direct Uploads (Free)</strong>
          <div class="muted small" style="line-height:1.55">
            1. Create a free account at <strong>dash.cloudflare.com</strong> and enable R2 (10 GB free, zero egress fees).<br>
            2. Open a terminal in the repo's <code>community-api/</code> folder (Node.js 20+ required).<br>
            3. Run <code>npm install</code> &amp;&amp; <code>npx wrangler login</code>.<br>
            4. Create R2 &amp; D1: <code>npx wrangler r2 bucket create kinetidesk-community</code> and <code>npx wrangler d1 create kinetidesk-community-db</code>.<br>
            5. Paste the printed <code>database_id</code> into <code>community-api/wrangler.toml</code>, then run <code>npm run db:init</code>.<br>
            6. Set your moderation key: <code>npx wrangler secret put ADMIN_KEY</code>.<br>
            7. Run <code>npm run deploy</code>, paste the printed <code>https://…workers.dev</code> URL above, and click <strong>Test Connection</strong>.
          </div>
        </div>`;
      return `
        <div class="settings-card">
          <label class="field-row"><span>Auto-Check Updates</span><input type="checkbox" id="s-upd" ${draft.autoCheckUpdates ? 'checked' : ''}></label>
          <div class="muted small">Checks GitHub Releases for new macOS, Windows, and Linux builds.</div>
          <div class="row">
            <button class="btn secondary" id="s-check-upd">Check Updates</button>
          </div>
        </div>`;
    };

    const close = () => {
      $('modal-content').classList.remove('settings-modal');
      $('modal-backdrop').classList.add('hidden');
    };

    const bindVisible = () => {
      const bindChk = (id, key) => { const el = $(id); if (el) el.onchange = () => { draft[key] = el.checked; }; };
      const bindVal = (id, key, fn) => { const el = $(id); if (el) el.onchange = () => { draft[key] = fn ? fn(el.value) : el.value; }; };
      bindChk('s-sync-theme', 'syncPresetsToTheme');
      bindChk('s-adv-search', 'showAdvancedSearch');
      bindChk('s-tray', 'keepRunningInTray');
      bindChk('s-show-tray', 'showMenuBarIcon');
      bindChk('s-mature', 'showMatureContent');
      bindChk('s-bat', 'pauseOnBattery');
      bindChk('s-upd', 'autoCheckUpdates');
      bindChk('s-reduce-motion', 'reduceMotion');
      bindChk('s-high-contrast', 'highContrast');
      bindChk('s-larger-controls', 'largerControls');
      bindVal('s-perf', 'performanceProfile');
      bindVal('s-ui-scale', 'uiScale', (v) => Number(v) || 1);
      if ($('s-comm')) $('s-comm').oninput = () => { draft.communityCatalogURL = $('s-comm').value; };
      if ($('s-comm-api')) $('s-comm-api').oninput = () => { draft.communityAPIBaseURL = $('s-comm-api').value; };
      if ($('s-test-api')) $('s-test-api').onclick = async () => {
        const h = await window.driftwall.healthCommunity(draft.communityAPIBaseURL.trim());
        showToast(h.ok ? `Connected! Max upload: ${h.maxUploadMB || 100} MB` : `Failed: ${h.error}`);
      };
      if ($('s-check-upd')) $('s-check-upd').onclick = async () => {
        const r = await window.driftwall.checkUpdates(true);
        showToast(r.available ? `Update v${r.info.version} available!` : (r.ok ? 'Up to date!' : r.error));
      };
      if ($('s-theme')) $('s-theme').onchange = () => {
        const val = $('s-theme').value;
        draft.themeVal = val;
        const root = document.documentElement;
        const themeVars = ['--bg', '--panel', '--card', '--elev', '--accent', '--accent2', '--text', '--muted', '--accent-ink'];
        if (val.startsWith('custom:')) {
          const cid = val.slice(7);
          const custom = (s.customThemes || []).find(t => t.id === cid);
          if (custom) {
            root.setAttribute('data-theme', 'custom');
            const vars = {
              '--bg': custom.bg, '--panel': custom.panel, '--card': custom.card, '--elev': custom.elevated,
              '--accent': custom.accent, '--accent2': custom.accent2, '--text': custom.text, '--muted': custom.muted,
              '--accent-ink': wcagAccentInk(custom.accent)
            };
            for (const [k, v] of Object.entries(vars)) if (v) root.style.setProperty(k, v);
          }
        } else {
          root.setAttribute('data-theme', val);
          themeVars.forEach(k => root.style.removeProperty(k));
        }
      };
      if ($('s-import-theme')) $('s-import-theme').onclick = () => $('s-theme-file').click();
      if ($('s-theme-file')) $('s-theme-file').onchange = async (e) => {
        const file = e.target.files?.[0];
        if (!file) return;
        try {
          const raw = JSON.parse(await file.text());
          const list = Array.isArray(raw.colors) ? raw.colors : [];
          const bg = raw.bgCanvas || raw.bg || raw.background || list[0] || '#14161F';
          const card = raw.bgCard || raw.card || raw.surface || list[1] || '#1F2230';
          const accent = raw.accent || raw.primary || list[2] || '#00D4FF';
          const accent2 = raw.accentSecondary || raw.accent2 || raw.secondary || list[3] || '#7C5CFF';
          const pal = {
            id: (crypto.randomUUID ? crypto.randomUUID() : String(Date.now())),
            key: 'custom-' + Date.now(),
            name: raw.name || file.name.replace(/\.json$/i, ''),
            isLight: Boolean(raw.isLight),
            bg, panel: raw.bgPanel || raw.panel || bg, card, elevated: raw.bgElevated || raw.elevated || card,
            accent, accent2, text: raw.textPrimary || raw.text || (raw.isLight ? '#2A2D3D' : '#F0F4FF'),
            muted: raw.textMuted || raw.muted || '#8E97AE'
          };
          const updated = [...(s.customThemes || []), pal];
          await window.driftwall.saveSettings({ customThemes: updated, selectedCustomThemeID: pal.id });
          showToast(`Imported palette "${pal.name}"`);
          close();
        } catch (err) {
          showToast(`Invalid palette JSON: ${err.message}`);
        }
      };
    };

    const renderSettings = () => {
      const q = query.trim().toLowerCase();
      const matched = q ? cats.filter(c => c.label.toLowerCase().includes(q) || c.kw.includes(q)) : cats.filter(c => c.id === activeCat);
      const curCat = cats.find(c => c.id === activeCat) || cats[0];
      const catButtons = cats.map(c => {
        const hi = q ? matched.includes(c) : c.id === activeCat;
      return `<button class="settings-cat${hi ? ' active' : ''}" data-cat="${c.id}">
          <span class="cat-badge" style="background:${c.color}">${c.icon}</span>
          <span>${c.label}</span>
        </button>`;
      }).join('');
      const bodyHTML = matched.length
        ? matched.map(c => `${q ? `<div class="nav-label" style="padding:2px 0">${c.label.toUpperCase()}</div>` : ''}${sectionHTML(c.id)}`).join('')
        : `<div class="muted small" style="padding:40px 0;text-align:center">No settings match “${escapeHTML(query)}”</div>`;

      const mc = $('modal-content');
      mc.classList.add('settings-modal');
      mc.innerHTML = `
        <div class="settings-side">
          <input id="s-search" class="settings-search" type="search" placeholder="Search settings…" value="${escapeHTML(query)}" aria-label="Search settings">
          <div style="display:flex;flex-direction:column;gap:2px;flex:1;overflow-y:auto">${catButtons}</div>
          <div class="muted small" style="padding:0 6px;font-family:ui-monospace,monospace">v${escapeHTML(state.version)}</div>
        </div>
        <div class="settings-main">
          <div class="settings-head">
            <span class="cat-badge" style="background:${q ? 'var(--accent)' : curCat.color};width:26px;height:26px">${q ? '⌕' : curCat.icon}</span>
            <h3 style="font-size:16px">${q ? `Results for “${escapeHTML(query)}”` : curCat.label}</h3>
            <div class="spacer"></div>
            <button class="mini-btn" id="s-x" aria-label="Close settings">✕</button>
          </div>
          <div class="settings-body">${bodyHTML}</div>
          <div class="settings-foot">
            <div class="spacer"></div>
            <button class="btn secondary" id="s-cancel">Cancel</button>
            <button class="btn primary" id="s-save">Save</button>
          </div>
        </div>`;
      $('modal-backdrop').classList.remove('hidden');

      const searchEl = $('s-search');
      searchEl.oninput = () => {
        query = searchEl.value;
        const pos = searchEl.selectionStart;
        renderSettings();
        const nextEl = $('s-search');
        nextEl.focus();
        try { nextEl.setSelectionRange(pos, pos); } catch {}
      };
      mc.querySelectorAll('[data-cat]').forEach(btn => {
        btn.onclick = () => { activeCat = btn.dataset.cat; query = ''; renderSettings(); };
      });
      $('s-x').onclick = () => { applyActiveTheme(); close(); };
      $('s-cancel').onclick = () => { applyActiveTheme(); close(); };
      $('s-save').onclick = () => {
        const isCustom = draft.themeVal.startsWith('custom:');
        window.driftwall.saveSettings({
          themeID: isCustom ? (s.themeID || 'obsidian') : draft.themeVal,
          selectedCustomThemeID: isCustom ? draft.themeVal.slice(7) : null,
          syncPresetsToTheme: draft.syncPresetsToTheme,
          showAdvancedSearch: draft.showAdvancedSearch,
          performanceProfile: draft.performanceProfile,
          keepRunningInTray: draft.keepRunningInTray,
          showMenuBarIcon: draft.showMenuBarIcon,
          showMatureContent: draft.showMatureContent,
          pauseOnBattery: draft.pauseOnBattery,
          autoCheckUpdates: draft.autoCheckUpdates,
          reduceMotion: draft.reduceMotion,
          highContrast: draft.highContrast,
          largerControls: draft.largerControls,
          uiScale: draft.uiScale,
          communityCatalogURL: draft.communityCatalogURL.trim(),
          communityAPIBaseURL: draft.communityAPIBaseURL.trim()
        });
        close();
      };
      bindVisible();
    };
    renderSettings();
  };

  $('insp-title').onchange = () => {
    const it = selectedItem();
    if (!it) return;
    const updated = state.items.map(i => i.id === it.id ? { ...i, title: $('insp-title').value.trim() || i.title } : i);
    window.driftwall.saveItems(updated.map(({ resolvedURL, ...rest }) => rest));
  };
  $('insp-fav').onclick = () => { if (selectedId) window.driftwall.toggleFavorite(selectedId); };
  $('insp-apply').onclick = () => { if (selectedId) { window.driftwall.applyWallpaper(selectedId, state.settings.lastSelectedDisplayKey || 'ALL'); showToast('Wallpaper applied!'); } };
  $('insp-delete').onclick = () => { if (selectedId) { const id = selectedId; selectedId = null; window.driftwall.deleteItem(id); } };
  $('modal-backdrop').onclick = (e) => {
    if (e.target.id === 'modal-backdrop') {
      $('modal-content').classList.remove('settings-modal');
      $('modal-backdrop').classList.add('hidden');
    }
  };
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !$('modal-backdrop').classList.contains('hidden')) {
      applyActiveTheme();
      $('modal-content').classList.remove('settings-modal');
      $('modal-backdrop').classList.add('hidden');
    }
  });

  window.driftwall.onStateChanged((s) => { state = s; scheduleRender(); });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && window.__stopStudioLoop) window.__stopStudioLoop();
    else if (section === 'studio' && window.__startStudioLoop) window.__startStudioLoop();
  });
  window.driftwall.onUpdateAvailable((info) => {
    const pill = $('update-pill');
    pill.textContent = `↓ Update v${info.version} available`;
    pill.classList.remove('hidden');
    pill.onclick = () => window.driftwall.openExternal(info.downloadURL || info.htmlURL);
  });
}

(async () => {
  bindUI();
  initStudio();
  state = await window.driftwall.getState();
  renderAll();
})();
