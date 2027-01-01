const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('driftwall', {
  getState: () => ipcRenderer.invoke('dw:get-state'),
  getVersion: () => ipcRenderer.invoke('dw:get-version'),
  getPlatform: () => process.platform,
  saveItems: (items) => ipcRenderer.invoke('dw:save-items', items),
  saveSettings: (settings) => ipcRenderer.invoke('dw:save-settings', settings),
  applyWallpaper: (itemId, displayKey) => ipcRenderer.invoke('dw:apply', itemId, displayKey),
  applyAll: (itemId) => ipcRenderer.invoke('dw:apply-all', itemId),
  togglePause: () => ipcRenderer.invoke('dw:toggle-pause'),
  toggleMute: () => ipcRenderer.invoke('dw:toggle-mute'),
  rotateNext: () => ipcRenderer.invoke('dw:rotate-next'),
  importFilesDialog: (kind) => ipcRenderer.invoke('dw:import-files', kind),
  importGIFBytes: (name, bytes, tags) => ipcRenderer.invoke('dw:import-gif-bytes', name, bytes, tags),
  importGIFURL: (url, title) => ipcRenderer.invoke('dw:import-gif-url', url, title),
  addWebsite: (payload) => ipcRenderer.invoke('dw:add-website', payload),
  deleteItem: (id) => ipcRenderer.invoke('dw:delete-item', id),
  duplicateItem: (id) => ipcRenderer.invoke('dw:duplicate-item', id),
  toggleFavorite: (id) => ipcRenderer.invoke('dw:toggle-favorite', id),
  revealItem: (id) => ipcRenderer.invoke('dw:reveal-item', id),
  openExternal: (url) => ipcRenderer.invoke('dw:open-external', url),
  fetchCommunity: () => ipcRenderer.invoke('dw:community-fetch'),
  installCommunity: (item) => ipcRenderer.invoke('dw:community-install', item),
  uploadCommunity: (payload) => ipcRenderer.invoke('dw:community-upload', payload),
  healthCommunity: (baseURL) => ipcRenderer.invoke('dw:community-health', baseURL),
  pendingCommunity: (adminKey) => ipcRenderer.invoke('dw:community-admin-pending', adminKey),
  moderateCommunity: (id, action, adminKey) => ipcRenderer.invoke('dw:community-admin-moderate', id, action, adminKey),
  checkUpdates: (manual) => ipcRenderer.invoke('dw:check-updates', manual),
  onStateChanged: (cb) => {
    const handler = (_evt, state) => cb(state);
    ipcRenderer.on('dw:state-changed', handler);
    return () => ipcRenderer.removeListener('dw:state-changed', handler);
  },
  onWallpaperPayload: (cb) => {
    const handler = (_evt, payload) => cb(payload);
    ipcRenderer.on('dw:wallpaper-payload', handler);
    return () => ipcRenderer.removeListener('dw:wallpaper-payload', handler);
  },
  onUpdateAvailable: (cb) => {
    const handler = (_evt, info) => cb(info);
    ipcRenderer.on('dw:update-available', handler);
    return () => ipcRenderer.removeListener('dw:update-available', handler);
  }
});
