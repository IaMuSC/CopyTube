// Runs at document start on youtube.com pages.
(() => {
  const AD_KEYS = ['adPlacements', 'adSlots', 'playerAds', 'adBreakHeartbeatParams'];
  const prune = (o) => {
    if (o && typeof o === 'object') {
      for (const k of AD_KEYS) delete o[k];
      if (o.playerResponse) prune(o.playerResponse);
    }
    return o;
  };

  // 1. Strip ad data from API responses.
  const parse = JSON.parse;
  JSON.parse = function (...args) { return prune(parse.apply(this, args)); };
  const json = Response.prototype.json;
  Response.prototype.json = function () { return json.call(this).then(prune); };

  // 2. The first video's data is assigned inline, not parsed.
  let initial;
  Object.defineProperty(window, 'ytInitialPlayerResponse', {
    configurable: true,
    get: () => initial,
    set: (v) => { initial = prune(v); },
  });

  // 3. Keep playing in the background: the page never learns it was hidden.
  Object.defineProperty(document, 'hidden', { configurable: true, get: () => false });
  Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => 'visible' });
  document.addEventListener('visibilitychange', (e) => e.stopImmediatePropagation(), true);

  // 4. Hide promoted items; skip any ad that still gets through.
  const css = `ytm-promoted-sparkles-web-renderer, ytm-promoted-video-renderer,
    ytm-companion-ad-renderer, ad-slot-renderer, ytm-statement-banner-renderer,
    ytd-ad-slot-renderer, ytmusic-mealbar-promo-renderer { display: none !important; }`;
  const shorts = `ytm-reel-shelf-renderer, ytm-shorts-lockup-view-model,
    ytm-rich-section-renderer:has(ytm-shorts-lockup-view-model),
    ytm-pivot-bar-item-renderer:has(.pivot-shorts) { display: none !important; }`;

  // The page's full-screen button opens the app's player instead.
  const toPlayer = window.webkit?.messageHandlers?.fullscreen;
  if (toPlayer) {
    // YouTube greys its button out when it thinks full screen is unsupported and never asks
    // for it, so the tap itself has to be caught.
    document.addEventListener('click', (e) => {
      // Its quality list only offers 360p here, so choosing quality also happens in the app's player.
      if (location.pathname !== '/watch') return;
      const quality = e.target.closest?.('.ytp-menuitem, ytm-menu-item');
      if (!e.target.closest?.('.ytp-fullscreen-button, .fullscreen-icon')
          && !/^\s*(畫質|画質|画质|Quality|화질)/.test(quality?.textContent ?? '')) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      toPlayer.postMessage('');
    }, true);
    for (const [proto, name] of [[window.Element?.prototype, 'requestFullscreen'], [window.Element?.prototype, 'webkitRequestFullscreen'],
                                 [window.HTMLVideoElement?.prototype, 'webkitEnterFullscreen']]) {
      const original = proto?.[name];
      if (!original) continue;
      proto[name] = function (...args) {
        if (location.pathname !== '/watch') return original.apply(this, args);
        toPlayer.postMessage('');
        return Promise.resolve();
      };
    }
  }

  // YouTube may start a machine-dubbed track in the viewer's language: go back to the original,
  // once per video, so a track picked by hand afterwards stays.
  let soundChecked;
  const originalSound = () => {
    const id = new URLSearchParams(location.search).get('v');
    if (!id || id === soundChecked) return;
    const player = document.getElementById('movie_player');
    const tracks = player?.getAvailableAudioTracks?.() ?? [];
    // YouTube numbers the original track 4, e.g. "zh-Hant.4".
    const original = tracks.length > 1 && tracks.find((track) => String(track.getLanguageInfo?.().id).endsWith('.4'));
    if (!original) return;
    player.setAudioTrack(original);
    soundChecked = id;
  };

  setInterval(() => {
    originalSound();
    // Show new videos from subscriptions instead of the recommended home feed.
    // Only when signed in: signed out, that page is blank.
    if (window.mytubeSubsHome && window.ytcfg?.get('LOGGED_IN') === true && ['m.youtube.com', 'www.youtube.com'].includes(location.hostname) && location.pathname === '/') {
      location.replace('/feed/subscriptions');
    }
    const root = document.documentElement;
    if (!root) return;
    if (!document.getElementById('mytube-css')) {
      const style = document.createElement('style');
      style.id = 'mytube-css';
      style.textContent = css + (window.mytubeBlockShorts ? shorts : '');
      root.appendChild(style);
    }
    const video = document.querySelector('.ad-showing video');
    if (video && isFinite(video.duration)) video.currentTime = video.duration;
    document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button')?.click();
  }, 500);
})();
