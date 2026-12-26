const { app, BrowserWindow, Menu, dialog, ipcMain, net, shell } = require('electron');
const { spawn } = require('child_process');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const core = require('./core');

const HOME = 'https://www.youtube.com';
const categories = ['哆啦A夢', '寶可夢', '戰鬥陀螺', '膽大黨', '中文學習', '日文學習', '英文學習', '韓文學習', '新聞'];
const MEDIA = /\.(mp4|m4a|webm|mp3|mov)$/i;
// The window shows pages from the internet, so it stays sandboxed.
const preferences = { preload: path.join(__dirname, 'preload.js'), sandbox: true, contextIsolation: true, nodeIntegration: false };

let win, playing, pageBeforeDownload;
const jobs = [];
const downloads = () => path.join(app.getPath('videos'), 'CopyTube');
// The two helper programs sit next to the app once packaged, and in bin/ while developing.
const tool = (name) => path.join(app.isPackaged ? process.resourcesPath : __dirname, 'bin',
  process.platform === 'win32' ? `${name}.exe` : name);
const favoritesFile = () => path.join(app.getPath('userData'), 'favorites.json');
const favorites = () => { try { return JSON.parse(fs.readFileSync(favoritesFile(), 'utf8')); } catch { return []; } };
const saveFavorites = (list) => fs.writeFileSync(favoritesFile(), JSON.stringify(list));

const page = (name) => win.loadFile(path.join(__dirname, name));
const message = (text) => dialog.showMessageBox(win, { message: text });
const listed = () => jobs.map(({ key, title, status, state }) => ({ key, title, status, state }));
const report = () => { if (win && !win.isDestroyed()) win.webContents.send('jobs', listed()); };

function run(args, onLine = () => {}, onStart = () => {}) {
  return new Promise((resolve, reject) => {
    // yt-dlp needs a JavaScript engine for YouTube; this app's own can act as one.
    const child = spawn(tool('yt-dlp'), args, { env: { ...process.env, ELECTRON_RUN_AS_NODE: '1', PYTHONUTF8: '1' } });
    onStart(child);
    let problem = '';
    child.stdout.on('data', (data) => String(data).split('\n').forEach(onLine));
    child.stderr.on('data', (data) => { problem = (problem + data).slice(-600); });
    child.on('error', reject);
    child.on('close', (code) => (code === 0 ? resolve() : reject(new Error(problem || `yt-dlp ${code}`))));
  });
}

// yt-dlp starts further programs of its own, so the whole tree has to stop.
function stop(child) {
  if (!child || child.exitCode !== null) return;
  if (process.platform === 'win32') spawn('taskkill', ['/pid', String(child.pid), '/t', '/f']);
  else child.kill();
}

// One download, from start until it finishes, fails (can be retried) or is cancelled.
// One video at a time; the others wait their turn in order.
function startNext() {
  if (jobs.some((job) => job.state === 'running')) return;
  const next = jobs.find((job) => job.state === 'waiting');
  if (next) download(next);
}

async function download(job) {
  job.state = 'running';
  job.status = '準備中';
  report();
  const folder = downloads();
  fs.mkdirSync(folder, { recursive: true });
  const common = { id: job.id, folder, ffmpeg: tool('ffmpeg'), node: process.execPath };
  const remember = (child) => { job.child = child; };
  try {
    await run(core.downloadArgs({ ...common, ...job.options }), (line) => {
      const percent = line.match(/\[download\]\s+([\d.]+)%/);
      if (percent) { job.status = `${percent[1]}%`; report(); }
    }, remember);
    // Subtitles are a bonus: a video without them is still a finished download.
    if (!job.cancelled) await run(core.subtitleArgs(common), undefined, remember).catch(() => {});
    job.state = 'done';
    job.status = '完成';
  } catch (error) {
    job.state = 'failed';
    job.status = `失敗：${error.message.split('\n').filter(Boolean).pop()}`;
  }
  report();
  startNext();
}

const has = (id) => jobs.some((job) => job.id === id && ['running', 'waiting'].includes(job.state))
  || (fs.existsSync(downloads()) && fs.readdirSync(downloads()).some((name) => MEDIA.test(name) && name.includes(`[${id}]`)));

// Subtitles are found by the video ID in the file name, or a .srt with the same name.
function subtitlesFor(file) {
  const folder = path.dirname(file);
  const id = path.basename(file).match(/\[([\w-]{11})\]/)?.[1];
  const read = (name) => (name ? core.parseSRT(fs.readFileSync(path.join(folder, name), 'utf8')) : []);
  const found = id ? fs.readdirSync(folder).filter((n) => n.startsWith(`subtitles [${id}].`) && n.endsWith('.srt')) : [];
  if (found.length) {
    const { original, translated } = core.chooseSubtitles(found);
    return core.pair(read(original), read(translated));
  }
  const same = `${path.parse(file).name}.srt`;
  return fs.existsSync(path.join(folder, same)) ? core.pair(read(same), []) : [];
}

function play(file) {
  playing = { title: path.parse(file).name, url: pathToFileURL(file).href, lines: subtitlesFor(file) };
  return page('player.html');
}

async function chooseFile() {
  const picked = await dialog.showOpenDialog(win, { properties: ['openFile'],
    filters: [{ name: '影音', extensions: ['mp4', 'm4a', 'webm', 'mp3', 'mov'] }] });
  if (!picked.canceled) await play(picked.filePaths[0]);
}

function addFavorite() {
  const url = win.webContents.getURL();
  if (!core.videoID(url)) return message('請先打開一部影片');
  const title = win.webContents.getTitle().replace(/ - YouTube.*$/, '');
  // A second time takes it out again.
  const others = favorites().filter((item) => core.videoID(item.url) !== core.videoID(url));
  const removing = others.length < favorites().length;
  saveFavorites(removing ? others : [{ url, title }, ...others]);
  return message(removing ? '已從最愛移除' : '已加入最愛');
}

function chooseDownload() {
  const url = win.webContents.getURL();
  if (!core.videoID(url)) return page('library.html');
  pageBeforeDownload = { id: core.videoID(url), title: win.webContents.getTitle().replace(/ - YouTube.*$/, '') };
  const sheet = new BrowserWindow({ parent: win, modal: true, width: 620, height: 130, title: '下載', webPreferences: preferences });
  sheet.setMenu(null);
  sheet.loadFile(path.join(__dirname, 'download.html'));
}

// Only the app's own pages may use these.
function handle(name, action) {
  ipcMain.handle(name, (event, ...args) => {
    if (!event.senderFrame.url.startsWith(pathToFileURL(__dirname).href)) throw new Error('not allowed');
    return action(...args);
  });
}
// The sandboxed preload cannot read files itself.
ipcMain.on('page-script', (event) => { event.returnValue = fs.readFileSync(path.join(__dirname, 'inject.js'), 'utf8'); });
const inFolder = (name) => path.join(downloads(), path.basename(name));
handle('library', () => ({
  files: fs.existsSync(downloads()) ? fs.readdirSync(downloads()).filter((n) => MEDIA.test(n) && !/\.(f\d+|temp)\./.test(n)).sort() : [],
  favorites: favorites(),
}));
handle('jobs', () => listed());
handle('retry', (key) => { const job = jobs.find((item) => item.key === key); if (job?.state === 'failed') { Object.assign(job, { state: 'waiting', status: '候選中' }); report(); startNext(); } });
handle('cancel', (key) => {
  const index = jobs.findIndex((item) => item.key === key);
  if (index < 0) return;
  jobs[index].cancelled = true;
  stop(jobs[index].child);
  jobs.splice(index, 1);
  report();
  startNext();
});
handle('play', (name) => play(inFolder(name)));
handle('media', () => playing);
handle('trash', (name) => shell.trashItem(inFolder(name)));
handle('watch', (url) => { if (core.videoID(url)) return win.loadURL(url); });
handle('unfavorite', (url) => saveFavorites(favorites().filter((item) => item.url !== url)));
handle('youtube', () => win.loadURL(HOME));
handle('library-page', () => page('library.html'));
handle('back', () => (win.webContents.navigationHistory.canGoBack() ? win.webContents.navigationHistory.goBack() : page('library.html')));
handle('choose', chooseFile);
handle('folder', () => { fs.mkdirSync(downloads(), { recursive: true }); return shell.openPath(downloads()); });
handle('download', async (options) => {
  const { id, title } = pageBeforeDownload;
  if (has(id)) {
    const { response } = await dialog.showMessageBox(win, { message: '這部影片已經下載過或正在下載', buttons: ['取消', '仍要下載'], cancelId: 0 });
    if (response === 0) return;
  }
  const job = { key: Date.now(), id, title, state: 'waiting', status: '候選中',
    options: { height: Number(options.height), audioKbps: Number(options.audioKbps), channels: Number(options.channels) } };
  jobs.push(job);
  startNext();
  await page('library.html');
});

async function checkForUpdate() {
  try {
    const reply = await net.fetch('https://api.github.com/repos/IaMuSC/CopyTube/releases/latest');
    const release = await reply.json();
    if (!reply.ok || !core.isNewer(release.tag_name, app.getVersion())) return;
    const { response } = await dialog.showMessageBox(win,
      { message: `有新版本 ${release.tag_name}`, buttons: ['查看', '稍後'], cancelId: 1 });
    if (response === 0) await shell.openExternal(release.html_url);
  } catch { /* offline: ask again next time */ }
}

app.whenReady().then(() => {
  win = new BrowserWindow({ width: 1280, height: 800, title: 'CopyTube', icon: path.join(__dirname, 'icon.png'), webPreferences: preferences });
  const go = (url) => () => win.loadURL(url);
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: 'CopyTube', submenu: [
      { label: 'YouTube', accelerator: 'CmdOrCtrl+1', click: go(HOME) },
      { label: 'YouTube Music', accelerator: 'CmdOrCtrl+2', click: go('https://music.youtube.com') },
      { label: '上一頁', accelerator: 'Alt+Left', click: () => win.webContents.navigationHistory.goBack() },
      { role: 'reload' }, { role: 'togglefullscreen' }, { role: 'quit' },
    ] },
    { label: '這部影片', submenu: [
      { label: '下載…', accelerator: 'CmdOrCtrl+S', click: chooseDownload },
      { label: '加入／移除最愛', accelerator: 'CmdOrCtrl+D', click: addFavorite },
    ] },
    { label: '媒體庫', submenu: [
      { label: '下載與最愛', accelerator: 'CmdOrCtrl+L', click: () => page('library.html') },
      { label: '開啟影音檔案…', accelerator: 'CmdOrCtrl+O', click: chooseFile },
    ] },
    { label: '分類', submenu: categories.map((name) =>
      ({ label: name, click: go(`${HOME}/results?search_query=${encodeURIComponent(name)}`) })) },
    { label: '支持', submenu: [
      { label: '分享學習用，請支持購買 YouTube Premium', click: () => shell.openExternal('https://www.youtube.com/premium') },
      { label: '公益捐款：創世基金會', click: () => shell.openExternal('https://www.genesis.org.tw/') },
    ] },
    { role: 'editMenu' },
  ]));
  if (process.env.SMOKE) return require('./smoke')({ app, win, play, run, core, tool });
  win.loadURL(HOME);
  checkForUpdate();
});

// yt-dlp would carry on by itself after the window is gone.
app.on('before-quit', () => jobs.forEach((job) => stop(job.child)));
app.on('window-all-closed', () => app.quit());
