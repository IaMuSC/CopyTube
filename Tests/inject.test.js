const assert = require('assert');
let asked = 0, native = 0;
class Element { requestFullscreen() { native++; } }
global.window = { Element, webkit: { messageHandlers: { fullscreen: { postMessage: () => asked++ } } } };
const listeners = {};
global.document = { addEventListener(name, f) { (listeners[name] ||= []).push(f); } };
global.Response = class { json() {} };
let tick;
global.setInterval = (f) => { tick = f; };
require('../Resources/inject.js');

const r = JSON.parse('{"adSlots":[1],"playerResponse":{"playerAds":[1],"videoDetails":{"id":"a"}}}');
assert.deepStrictEqual(r, { playerResponse: { videoDetails: { id: 'a' } } });
window.ytInitialPlayerResponse = { adPlacements: [1], ok: 1 };
assert.deepStrictEqual(window.ytInitialPlayerResponse, { ok: 1 });
assert.strictEqual(JSON.parse('null'), null);
assert.strictEqual(document.hidden, false);
const visit = (hostname, pathname, on, signedIn = true) => {
  window.ytcfg = { get: () => signedIn };
  let to = null;
  window.mytubeSubsHome = on;
  global.location = { hostname, pathname, replace: (u) => { to = u; } };
  tick();
  return to;
};
assert.strictEqual(visit('m.youtube.com', '/', true), '/feed/subscriptions');
assert.strictEqual(visit('m.youtube.com', '/', false), null);
assert.strictEqual(visit('www.youtube.com', '/', true), '/feed/subscriptions');
assert.strictEqual(visit('m.youtube.com', '/', true, false), null);
assert.strictEqual(visit('m.youtube.com', '/watch', true), null);
assert.strictEqual(visit('music.youtube.com', '/', true), null);
global.location = { pathname: '/watch' };
new Element().requestFullscreen();
global.location = { pathname: '/' };
new Element().requestFullscreen();
assert.deepStrictEqual([asked, native], [1, 1]);   // video page goes to the app, others behave as before
global.location = { pathname: '/watch' };
const hit = (selector, text) => listeners.click.forEach((f) => f({ preventDefault() {}, stopImmediatePropagation() {},
  target: { closest: (s) => (s.includes(selector) ? { textContent: text } : null) } }));
hit('.ytp-fullscreen-button', ''); hit('.ytp-menuitem', '畫質 360p'); hit('.ytp-menuitem', '播放速度'); hit('.other', '');
assert.strictEqual(asked, 3);   // the full-screen button goes to the app, other taps don't
// A dubbed video is switched back to its original sound once, then left alone.
const track = (id) => ({ getLanguageInfo: () => ({ id }) });
const chosen = [];
document.getElementById = (id) => (id === 'movie_player'
  ? { getAvailableAudioTracks: () => [track('en-US.10'), track('zh-Hant.4')], setAudioTrack: (t) => chosen.push(t.getLanguageInfo().id) } : null);
global.location = { pathname: '/watch', search: '?v=abc' };
tick(); tick();
assert.deepStrictEqual(chosen, ['zh-Hant.4']);
console.log('PASS');
