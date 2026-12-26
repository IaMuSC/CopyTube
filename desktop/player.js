const $ = (id) => document.getElementById(id);
const t = (text) => copytube.t(text);
const video = $('video');
let lines = [], loop = [], current = -1, timer;

const clock = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
const flash = (text) => { $('hint').textContent = text; clearTimeout(timer); timer = setTimeout(() => $('hint').textContent = '', 800); };
const toggle = () => (video.paused ? video.play() : video.pause());
const skip = (s) => { video.currentTime += s; flash(s > 0 ? t('快進 10 秒') : t('後退 10 秒')); };

for (const speed of [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 5]) $('speed').add(new Option(`${speed}x`, speed, speed === 1, speed === 1));
$('speed').onchange = () => { video.playbackRate = Number($('speed').value); };

copytube.call('media').then((media) => {
  document.title = media.title;
  video.src = media.url;
  video.play();
  lines = media.lines;
  $('lyrics').replaceChildren(...lines.map((line) => {
    const p = document.createElement('p');
    p.textContent = line.text;
    const small = document.createElement('small');
    small.textContent = line.translation;
    p.append(small);
    p.onclick = () => { video.currentTime = line.start; video.play(); };
    return p;
  }));
});

video.ontimeupdate = () => {
  const t = video.currentTime;
  if (loop.length === 2 && t >= loop[1]) video.currentTime = loop[0];
  $('clock').textContent = `${clock(t)} / ${clock(video.duration || 0)}`;
  $('seek').max = video.duration || 0;
  $('seek').value = t;
  const index = lines.findLastIndex((line) => line.start <= t);
  const line = index >= 0 && t <= lines[index].end + 0.5 ? lines[index] : null;
  $('caption').textContent = line && $('subtitle').classList.contains('on') ? [line.text, line.translation].filter(Boolean).join('\n') : '';
  if (index !== current) {
    $('lyrics').children[current]?.classList.remove('now');
    $('lyrics').children[index]?.classList.add('now');
    $('lyrics').children[index]?.scrollIntoView({ block: 'center', behavior: 'smooth' });
    current = index;
  }
};
video.onplay = video.onpause = () => { $('play').textContent = video.paused ? t('播放') : t('暫停'); };

$('seek').oninput = () => { video.currentTime = Number($('seek').value); };
$('play').onclick = toggle;
$('back').onclick = () => copytube.call('back');
$('loop').onclick = () => {
  if (loop.length === 2) loop = [];
  else if (loop.length === 0 || video.currentTime > loop[0] + 0.5) loop.push(video.currentTime);
  $('loop').textContent = ['A-B', 'A-…', 'A-B ✓'][loop.length];
};
$('subtitle').onclick = () => $('subtitle').classList.toggle('on');
$('words').onclick = () => { $('lyrics').hidden = !$('lyrics').hidden; $('words').classList.toggle('on'); };
$('pip').onclick = () => (document.pictureInPictureElement ? document.exitPictureInPicture() : video.requestPictureInPicture());
$('full').onclick = () => (document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen());

// Double click: right half +10 s, left half -10 s. Drag up or down: right half volume, left half brightness.
const stage = $('stage');
const rightHalf = (e) => e.clientX > stage.clientWidth / 2;
stage.ondblclick = (e) => skip(rightHalf(e) ? 10 : -10);
stage.onpointerdown = (down) => {
  const right = rightHalf(down);
  const start = right ? video.volume : Number(video.dataset.light ?? 1);
  stage.onpointermove = (move) => {
    const moved = down.clientY - move.clientY;
    if (Math.abs(moved) < 15) return;
    const value = Math.min(Math.max(start + moved / stage.clientHeight * 1.3, right ? 0 : 0.2), 1);
    if (right) video.volume = value; else { video.dataset.light = value; video.style.filter = `brightness(${value})`; }
    flash(`${right ? t('音量') : t('亮度')} ${Math.round(value * 100)}%`);
  };
  stage.setPointerCapture(down.pointerId);
};
stage.onpointerup = () => { stage.onpointermove = null; };

document.onkeydown = (e) => {
  if (e.key === ' ') { e.preventDefault(); toggle(); }
  // preventDefault: a focused seek bar or speed list would also move, undoing the skip.
  if (e.key === 'ArrowRight') { e.preventDefault(); skip(10); }
  if (e.key === 'ArrowLeft') { e.preventDefault(); skip(-10); }
  if (e.key === 'Escape' && !document.fullscreenElement) copytube.call('back');
};
