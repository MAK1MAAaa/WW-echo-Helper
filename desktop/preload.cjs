const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('echoStorage', {
  load: () => ipcRenderer.invoke('echo:load'),
  save: (text) => ipcRenderer.invoke('echo:save', text),
  importJson: () => ipcRenderer.invoke('echo:import'),
  exportJson: (text) => ipcRenderer.invoke('echo:export', text),
});
