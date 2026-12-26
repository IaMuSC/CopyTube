const assert = require('assert');
const c = require('./core');
assert.strictEqual(c.videoID('https://www.youtube.com/watch?v=abc&t=1'), 'abc');
assert.strictEqual(c.videoID('https://music.youtube.com/watch?v=abc'), 'abc');
assert.strictEqual(c.videoID('https://evil.com/watch?v=abc'), null);
const lines = c.parseSRT('1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>Hi</i>\r\n\r\n2\r\n00:01:00,000 --> 00:01:02,000\r\nBye\r\n');
assert.deepStrictEqual(lines.map((l) => [l.start, l.end, l.text]), [[1.5, 3, 'Hi'], [60, 62, 'Bye']]);
assert.strictEqual(c.pair(lines, [{ start: 59, end: 62, text: '再見' }])[1].translation, '再見');
assert.deepStrictEqual(c.chooseSubtitles(['s.en.srt', 's.ja-orig.srt', 's.zh-Hant.srt']),
  { original: 's.ja-orig.srt', translated: 's.zh-Hant.srt' });
const args = c.downloadArgs({ id: 'x', height: 1080, audioKbps: 128, channels: 8, folder: 'f', ffmpeg: 'm', node: 'n' });
assert.ok(args.includes('--merge-output-format') && args[args.indexOf('-N') + 1] === '8');
assert.ok(c.downloadArgs({ id: 'x', height: 0, audioKbps: 128, channels: 2, folder: 'f', ffmpeg: 'm', node: 'n' }).includes('-x'));
assert.ok(require('./core').isNewer('v1.10.0', '1.9.2'));
assert.ok(!require('./core').isNewer('v1.1.0', '1.1.0'));
console.log('PASS');

// Every piece of Chinese text on screen has all three translations.
const fs = require('fs');
const { table } = require('./i18n');
const read = (name) => fs.readFileSync(require('path').join(__dirname, name), 'utf8');
const used = [
  ...['main.js', 'library.js', 'player.js'].flatMap((n) => [...read(n).matchAll(/\bt\('([^']+)'\)/g)].map((m) => m[1])),
  ...['library.html', 'player.html', 'download.html'].flatMap((n) => [...read(n).replace(/<style[\s\S]*?<\/style>/g, '').matchAll(/>([^<>]*[\u4e00-\u9fff][^<>]*)</g)].map((m) => m[1].trim())),
];
for (const text of used) assert.deepStrictEqual(Object.keys(table[text] ?? {}), ['en', 'ja', 'ko'], text);
console.log('PASS translations', used.length);
