// Run by the build: does the page script run, and can the player play a file with subtitles?
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

module.exports = async ({ app, win, play, run, core, tool }) => {
  const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  const check = (name, ok) => { console.log('SMOKE', name, ok ? 'PASS' : 'FAIL'); if (!ok) app.exit(1); };
  setTimeout(() => { console.log('SMOKE TIMEOUT'); app.exit(1); }, 240000);
  try {
    await win.loadURL('https://www.youtube.com');
    await wait(5000);
    check('page script', await win.webContents.executeJavaScript('!!document.getElementById("mytube-css") && document.hidden === false'));

    const folder = fs.mkdtempSync(path.join(app.getPath('temp'), 'copytube-'));
    const file = path.join(folder, 'clip.mp4');
    execFileSync(tool('ffmpeg'), ['-f', 'lavfi', '-i', 'testsrc=duration=30:size=320x240', '-f', 'lavfi', '-i', 'sine=duration=30',
      '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', file]);
    fs.writeFileSync(path.join(folder, 'clip.srt'), '1\n00:00:00,000 --> 00:00:30,000\nhello test\n');
    await play(file);
    await wait(4000);
    check('player', await win.webContents.executeJavaScript(
      'video.duration > 29 && video.currentTime > 1 && caption.textContent.includes("hello test")'));
    await win.webContents.executeJavaScript('video.currentTime = 5; document.getElementById("stage").dispatchEvent(new MouseEvent("dblclick", { clientX: innerWidth - 5 }))');
    check('skip', await win.webContents.executeJavaScript('video.currentTime >= 14.5'));

    // YouTube often refuses data-centre addresses, so this one only reports.
    try {
      await run(core.downloadArgs({ id: 'aqz-KE-bpKQ', height: 360, audioKbps: 128, channels: 4, folder, ffmpeg: tool('ffmpeg'), node: process.execPath }));
      console.log('SMOKE download PASS', fs.readdirSync(folder).filter((n) => n.includes('360p')).length);
    } catch (error) { console.log('SMOKE download SKIPPED', error.message.split('\n').filter(Boolean).pop()); }
    app.exit(0);
  } catch (error) { console.log('SMOKE ERROR', error.message); app.exit(1); }
};
