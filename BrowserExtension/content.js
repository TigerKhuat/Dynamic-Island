(() => {
  let documentID = crypto.randomUUID(), lastURL = location.href, inFlight = false;
  function context() {
    // YouTube can defer its navigation-finish event until after a preroll ad.
    // Track the actual URL every heartbeat rather than suspending ad detection.
    if (lastURL !== location.href) { lastURL = location.href; documentID = crypto.randomUUID(); }
    const url = new URL(location.href);
    const videoID = url.pathname === '/watch' ? url.searchParams.get('v') : null;
    if (!/^[A-Za-z0-9_-]{11}$/.test(videoID || '')) return null;
    const player = document.getElementById('movie_player');
    const video = player?.querySelector('video');
    return { videoID, documentID, title: (document.title || '').replace(/ - YouTube$/, '').slice(0, 400),
      playing: !!video && !video.paused && !video.ended, skippable: !!NotchAdDetector.skipButton(player) };
  }
  let lastReport = 0, reportTimer;
  function report() {
    if (Date.now() - lastReport < 200) {
      if (!reportTimer) reportTimer = setTimeout(() => { reportTimer = undefined; report(); }, 200);
      return;
    }
    lastReport = Date.now();
    try { chrome.runtime.sendMessage({ kind: 'status', state: context() }).catch(() => {}); } catch { /* Extension reloaded. */ }
  }
  let preparedSkip;
  function confirm(prepared, reply) {
    let attempts = 0;
    function check() {
      const next = context(), sameVideo = next && next.documentID === prepared.current.documentID && next.videoID === prepared.current.videoID;
      const source = prepared.player.querySelector('video')?.currentSrc;
      const success = !!sameVideo && (!NotchAdDetector.skipButton(prepared.player) || !prepared.button.isConnected ||
        (!!prepared.videoSource && !!source && source !== prepared.videoSource));
      if (success || !sameVideo || ++attempts >= 6) {
        inFlight = false;
        report();
        reply({ success, reason: success ? 'skipped' : 'click-not-confirmed' });
      } else setTimeout(check, 150);
    }
    setTimeout(check, 150);
  }
  chrome.runtime.onMessage.addListener((message, _sender, reply) => {
    if (!['skip', 'prepareSkip', 'confirmSkip'].includes(message?.kind)) return;
    const current = context();
    if (message.kind === 'confirmSkip') {
      const prepared = preparedSkip;
      if (!prepared || prepared.requestID !== message.requestID) { reply({ success: false }); return; }
      preparedSkip = undefined;
      confirm(prepared, reply);
      return true;
    }
    if (inFlight || !current || current.documentID.toLowerCase() !== String(message.documentID).toLowerCase() || current.videoID !== message.videoID ||
        !current.skippable || message.expiresAt * 1000 <= Date.now()) { reply({ success: false }); return; }
    const player = document.getElementById('movie_player'), button = NotchAdDetector.skipButton(player);
    if (!button) { reply({ success: false }); return; }
    if (message.kind === 'prepareSkip') {
      const rect = button.getBoundingClientRect(), x = rect.x + rect.width / 2, y = rect.y + rect.height / 2;
      const top = document.elementFromPoint(x, y);
      if (!Number.isFinite(x) || !Number.isFinite(y) || x <= 0 || y <= 0 || x >= innerWidth || y >= innerHeight ||
          (top !== button && !button.contains(top))) { reply({ ready: false }); return; }
      preparedSkip = { requestID: message.requestID, current, button, player, videoSource: player.querySelector('video')?.currentSrc };
      reply({ ready: true, x, y, viewportWidth: innerWidth, viewportHeight: innerHeight });
      return;
    }
    inFlight = true;
    const videoSource = player.querySelector('video')?.currentSrc;
    button.click(); // Exactly one click on the currently available native control.
    confirm({ current, button, player, videoSource }, reply);
    return true;
  });
  document.addEventListener('yt-navigate-start', () => { documentID = crypto.randomUUID(); report(); });
  document.addEventListener('yt-navigate-finish', report);
  const observer = new MutationObserver(report);
  // Observe the player itself; keep the observer attached across SPA player replacement.
  let watched;
  setInterval(() => {
    const player = document.getElementById('movie_player');
    if (player !== watched) {
      observer.disconnect(); watched = player;
      if (player) observer.observe(player, { attributes: true, childList: true, subtree: true, attributeFilter: ['class', 'style', 'disabled', 'aria-disabled'] });
    }
    report();
  }, 1000);
  report();
})();
