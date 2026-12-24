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
