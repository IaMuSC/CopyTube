const { app, BrowserWindow, Menu, dialog, ipcMain, net, shell } = require('electron');
const { spawn } = require('child_process');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const core = require('./core');
const i18n = require('./i18n');

const HOME = 'https://www.youtube.com';
const t = (text) => i18n.translate(app.getLocale(), text);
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
  job.status = t('準備中');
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
    // YouTube's translation often fails the first time, so try up to three times.
    for (let attempt = 1; attempt <= 3 && !job.cancelled; attempt++) {
      try { await run(core.subtitleArgs(common), undefined, remember); break; }
      catch { await new Promise((resolve) => setTimeout(resolve, attempt * 3000)); }
    }
    job.state = 'done';
    job.status = t('完成');
  } catch (error) {
    job.state = 'failed';
    job.status = `${t('失敗：')}${error.message.split('\n').filter(Boolean).pop()}`;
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
    filters: [{ name: t('影音'), extensions: ['mp4', 'm4a', 'webm', 'mp3', 'mov'] }] });
  if (!picked.canceled) await play(picked.filePaths[0]);
}

function addFavorite() {
  const url = win.webContents.getURL();
  if (!core.videoID(url)) return message(t('請先打開一部影片'));
  const title = win.webContents.getTitle().replace(/ - YouTube.*$/, '');
  // A second time takes it out again.
  const others = favorites().filter((item) => core.videoID(item.url) !== core.videoID(url));
  const removing = others.length < favorites().length;
  saveFavorites(removing ? others : [{ url, title }, ...others]);
  return message(removing ? t('已從最愛移除') : t('已加入最愛'));
}

function chooseDownload() {
  const url = win.webContents.getURL();
  if (!core.videoID(url)) return page('library.html');
  pageBeforeDownload = { id: core.videoID(url), title: win.webContents.getTitle().replace(/ - YouTube.*$/, '') };
  const sheet = new BrowserWindow({ parent: win, modal: true, width: 620, height: 130, title: t('下載'), webPreferences: preferences });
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
// The app's own pages translate themselves.
ipcMain.on('strings', (event) => { event.returnValue = Object.fromEntries(Object.keys(i18n.table).map((key) => [key, t(key)])); });
ipcMain.on('page-script', (event) => { event.returnValue = fs.readFileSync(path.join(__dirname, 'inject.js'), 'utf8'); });
const inFolder = (name) => path.join(downloads(), path.basename(name));
handle('library', () => ({
  files: fs.existsSync(downloads()) ? fs.readdirSync(downloads()).filter((n) => MEDIA.test(n) && !/\.(f\d+|temp)\./.test(n)).sort() : [],
  favorites: favorites(),
}));
handle('jobs', () => listed());
handle('retry', (key) => { const job = jobs.find((item) => item.key === key); if (job?.state === 'failed') { Object.assign(job, { state: 'waiting', status: t('候選中') }); report(); startNext(); } });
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
    const { response } = await dialog.showMessageBox(win, { message: t('這部影片已經下載過或正在下載'), buttons: [t('取消'), t('仍要下載')], cancelId: 0 });
    if (response === 0) return;
  }
  const job = { key: Date.now(), id, title, state: 'waiting', status: t('候選中'),
    options: { height: Number(options.height), audioKbps: Number(options.audioKbps), channels: Number(options.channels) } };
  jobs.push(job);
  startNext();
  await page('library.html');
});

const settingsFile = () => path.join(app.getPath('userData'), 'settings.json');
const autoUpdate = () => { try { return JSON.parse(fs.readFileSync(settingsFile(), 'utf8')).autoUpdate !== false; } catch { return true; } };

async function checkForUpdate(byHand) {
  try {
    const reply = await net.fetch('https://api.github.com/repos/IaMuSC/CopyTube/releases/latest');
    const release = await reply.json();
    if (!reply.ok) throw new Error(`GitHub ${reply.status}`);
    if (!core.isNewer(release.tag_name, app.getVersion())) return byHand && message(t('已是最新版本'));
    const { response } = await dialog.showMessageBox(win,
      { message: `${t('有新版本')} ${release.tag_name}`, buttons: [t('查看'), t('稍後')], cancelId: 1 });
    if (response === 0) await shell.openExternal(release.html_url);
  } catch {
    if (byHand) await message(t('無法檢查更新，請確認網路'));   // by itself: ask again next time
  }
}

app.whenReady().then(() => {
  win = new BrowserWindow({ width: 1280, height: 800, title: 'CopyTube', icon: path.join(__dirname, 'icon.png'), webPreferences: preferences });
  const go = (url) => () => win.loadURL(url);
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: 'CopyTube', submenu: [
      { label: 'YouTube', accelerator: 'CmdOrCtrl+1', click: go(HOME) },
      { label: 'YouTube Music', accelerator: 'CmdOrCtrl+2', click: go('https://music.youtube.com') },
      { label: t('上一頁'), accelerator: 'Alt+Left', click: () => win.webContents.navigationHistory.goBack() },
      { role: 'reload' }, { role: 'togglefullscreen' }, { type: 'separator' },
      { label: t('檢查更新'), click: () => checkForUpdate(true) },
      { label: t('自動檢查更新'), type: 'checkbox', checked: autoUpdate(),
        click: (item) => fs.writeFileSync(settingsFile(), JSON.stringify({ autoUpdate: item.checked })) },
      { type: 'separator' }, { role: 'quit' },
    ] },
    { label: t('這部影片'), submenu: [
      { label: t('下載…'), accelerator: 'CmdOrCtrl+S', click: chooseDownload },
      { label: t('加入／移除最愛'), accelerator: 'CmdOrCtrl+D', click: addFavorite },
    ] },
    { label: t('媒體庫'), submenu: [
      { label: t('下載與最愛'), accelerator: 'CmdOrCtrl+L', click: () => page('library.html') },
      { label: t('開啟影音檔案…'), accelerator: 'CmdOrCtrl+O', click: chooseFile },
    ] },
    { label: t('分類'), submenu: i18n.categories(app.getLocale()).map((name) =>
      ({ label: name, click: go(`${HOME}/results?search_query=${encodeURIComponent(name)}`) })) },
    { label: t('支持'), submenu: [
      { label: t('分享學習用，請支持購買 YouTube Premium'), click: () => shell.openExternal('https://www.youtube.com/premium') },
      { label: t('公益捐款：創世基金會'), click: () => shell.openExternal('https://www.genesis.org.tw/') },
    ] },
    { role: 'editMenu' },
  ]));
  if (process.env.SMOKE) return require('./smoke')({ app, win, play, run, core, tool });
  win.loadURL(HOME);
  if (autoUpdate()) checkForUpdate(false);
});

// yt-dlp would carry on by itself after the window is gone.
app.on('before-quit', () => jobs.forEach((job) => stop(job.child)));
app.on('window-all-closed', () => app.quit());
