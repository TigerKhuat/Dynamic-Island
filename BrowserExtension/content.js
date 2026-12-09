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
  chrome.runtime.onMessage.addListener((message, _sender, reply) => {
    if (message?.kind !== 'skip') return;
    const current = context();
    if (inFlight || !current || current.documentID.toLowerCase() !== String(message.documentID).toLowerCase() || current.videoID !== message.videoID ||
        !current.skippable || message.expiresAt * 1000 <= Date.now()) { reply({ success: false }); return; }
    const player = document.getElementById('movie_player'), button = NotchAdDetector.skipButton(player);
    if (!button) { reply({ success: false }); return; }
    inFlight = true;
    button.click(); // Exactly one click on the currently available native control.
    setTimeout(() => {
      const next = context();
      const success = !!next && next.documentID === current.documentID && next.videoID === current.videoID &&
        (!NotchAdDetector.skipButton(player) || !button.isConnected);
      inFlight = false;
      report();
      reply({ success });
    }, 350);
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
