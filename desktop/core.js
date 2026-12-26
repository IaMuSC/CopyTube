// Pure logic, shared by the app and its test.
const path = require('path');

function videoID(address) {
  try {
    const url = new URL(address);
    return /(^|\.)youtube\.com$/.test(url.hostname) && url.pathname === '/watch' ? url.searchParams.get('v') : null;
  } catch { return null; }
}

// Arguments for yt-dlp. `height` 0 means audio only; `channels` is how many pieces are fetched at once.
function downloadArgs({ id, height, audioKbps, channels, folder, ffmpeg, node }) {
  const format = height
    ? `bv*[height<=${height}][ext=mp4]+ba[abr<=${audioKbps}][ext=m4a]/bv*[height<=${height}]+ba/b[height<=${height}]`
    : `ba[abr<=${audioKbps}][ext=m4a]/ba`;
  return ['--no-playlist', '--newline', '--js-runtimes', `node:${node}`, '--ffmpeg-location', ffmpeg,
    '-N', String(channels), '-f', format,
    ...(height ? ['--merge-output-format', 'mp4'] : ['-x', '--audio-format', 'm4a']),
    '-o', path.join(folder, `%(title).60B [%(id)s] ${height ? '%(height)sp' : 'audio'}.%(ext)s`),   // the height actually received
    `https://www.youtube.com/watch?v=${id}`];
}

function subtitleArgs({ id, folder, ffmpeg, node }) {
  return ['--no-playlist', '--skip-download', '--write-subs', '--write-auto-subs', '--sub-langs', '.*-orig,zh-Hant,en,ja,ko',
    '--convert-subs', 'srt', '--js-runtimes', `node:${node}`, '--ffmpeg-location', ffmpeg,
    '-o', path.join(folder, `subtitles [${id}].%(ext)s`), `https://www.youtube.com/watch?v=${id}`];
}

function parseSRT(text) {
  const seconds = (stamp) => stamp.replace(',', '.').split(':').reduce((total, part) => total * 60 + Number(part), 0);
  return text.replace(/\r/g, '').split('\n\n').flatMap((block) => {
    const rows = block.split('\n');
    const at = rows.findIndex((row) => row.includes('-->'));
    if (at < 0) return [];
    const [start, , end] = rows[at].split(' ');
    const words = rows.slice(at + 1).join(' ').replace(/<[^>]*>/g, '').trim();
    return words ? [{ start: seconds(start), end: seconds(end), text: words }] : [];
  });
}

// Puts each translated line next to the original line it overlaps most.
function pair(original, translated) {
  return original.map((line) => {
    let best = '', overlap = 0;
    for (const other of translated) {
      const shared = Math.min(line.end, other.end) - Math.max(line.start, other.start);
      if (shared > overlap) { overlap = shared; best = other.text; }
    }
    return { ...line, translation: best };
  });
}

// Which of a video's subtitle files are the original and the Chinese one.
function chooseSubtitles(names) {
  const language = (name) => name.split('.').at(-2);
  const translated = names.find((name) => language(name) === 'zh-Hant');
  const others = names.filter((name) => name !== translated);
  const original = others.find((name) => language(name).endsWith('-orig'))
    ?? ['en', 'ja', 'ko'].map((code) => others.find((name) => language(name) === code)).find(Boolean)
    ?? others[0];
  return { original: original ?? translated, translated: original ? translated : undefined };
}

// "v1.10.0" is newer than "1.9.2": compare the numbers, not the text.
const isNewer = (tag, installed) => String(tag).replace(/^v/, '').localeCompare(installed, undefined, { numeric: true }) > 0;

module.exports = { isNewer, videoID, downloadArgs, subtitleArgs, parseSRT, pair, chooseSubtitles };
