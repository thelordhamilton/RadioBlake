const { contextBridge, ipcRenderer, webUtils } = require('electron');

contextBridge.exposeInMainWorld('radioBlake', {
  getLibrary: () => ipcRenderer.invoke('library:get'),
  rescanLibrary: () => ipcRenderer.invoke('library:rescan'),
  openFolder: () => ipcRenderer.invoke('library:openFolder'),
  importFiles: () => ipcRenderer.invoke('library:importFiles'),
  importDropped: (paths) => ipcRenderer.invoke('library:importDropped', paths),
  chooseFolder: () => ipcRenderer.invoke('library:chooseFolder'),
  getPathForFile: (file) => (webUtils && typeof webUtils.getPathForFile === 'function' ? webUtils.getPathForFile(file) : file.path),
  windowControl: (action) => ipcRenderer.send('window:control', action),
  // Live Floating Desktop Widget Pill IPC
  sendPlaybackState: (state) => ipcRenderer.send('playback:update', state),
  sendWidgetCommand: (cmd) => ipcRenderer.send('widget:command', cmd),
  getWidgetVisible: () => ipcRenderer.invoke('widget:getVisible'),
  setWidgetVisible: (visible) => ipcRenderer.invoke('widget:setVisible', visible),
  onPlaybackState: (callback) => {
    const listener = (_event, state) => callback(state);
    ipcRenderer.on('playback:state', listener);
    return () => ipcRenderer.removeListener('playback:state', listener);
  },
  onWidgetCommand: (callback) => {
    const listener = (_event, cmd) => callback(cmd);
    ipcRenderer.on('widget:command', listener);
    return () => ipcRenderer.removeListener('widget:command', listener);
  },
  onLibraryUpdated: (callback) => {
    const listener = (_event, data) => callback(data);
    ipcRenderer.on('library:updated', listener);
    return () => ipcRenderer.removeListener('library:updated', listener);
  },
  onMaximizedChanged: (callback) => {
    const listener = (_event, isMax) => callback(Boolean(isMax));
    ipcRenderer.on('window:maximized', listener);
    return () => ipcRenderer.removeListener('window:maximized', listener);
  }
});
