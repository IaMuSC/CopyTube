// YouTube pages get the same script as the iPhone app; only the app's own pages get the app functions.
const { contextBridge, ipcRenderer, webFrame } = require('electron');
if (location.protocol === 'file:') {
  contextBridge.exposeInMainWorld('copytube', {
    call: (name, ...args) => ipcRenderer.invoke(name, ...args),
    onJobs: (listener) => ipcRenderer.on('jobs', (_, jobs) => listener(jobs)),
  });
} else if (/(^|\.)youtube\.com$/.test(location.hostname)) {
  // Asked synchronously: the script has to run before the page's own.
  webFrame.executeJavaScript(ipcRenderer.sendSync('page-script'));
}
