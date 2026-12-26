// YouTube pages get the same script as the iPhone app; only the app's own pages get the app functions.
const { contextBridge, ipcRenderer, webFrame } = require('electron');
if (location.protocol === 'file:') {
  const strings = ipcRenderer.sendSync('strings');
  const t = (text) => strings[text] ?? text;
  window.addEventListener('DOMContentLoaded', () => {
    const walker = document.createTreeWalker(document.documentElement, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const text = node.textContent.trim();
      if (strings[text]) node.textContent = node.textContent.replace(text, strings[text]);
    }
  });
  contextBridge.exposeInMainWorld('copytube', {
    t,
    call: (name, ...args) => ipcRenderer.invoke(name, ...args),
    onJobs: (listener) => ipcRenderer.on('jobs', (_, jobs) => listener(jobs)),
  });
} else if (/(^|\.)youtube\.com$/.test(location.hostname)) {
  // Asked synchronously: the script has to run before the page's own.
  webFrame.executeJavaScript(ipcRenderer.sendSync('page-script'));
}
