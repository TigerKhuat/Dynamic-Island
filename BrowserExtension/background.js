importScripts('trusted-skip.js');
const HOST = 'com.tigerkhuat.notch.youtube';
const states = new Map(), requests = new Set(), revisions = new Map();
let port, sending = false;
const validID = id => typeof id === 'string' && /^[A-Za-z0-9_-]{11}$/.test(id);
const validUUID = id => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);
function youtubeWatch(url) {
  try { const u = new URL(url); return u.origin === 'https://www.youtube.com' && u.pathname === '/watch' && validID(u.searchParams.get('v')); } catch { return false; }
}
function connect() {
  if (port) return;
  try {
    port = chrome.runtime.connectNative(HOST);
    port.onDisconnect.addListener(() => { void chrome.runtime.lastError; port = undefined; });
    port.onMessage.addListener(async command => {
      if (command?.kind !== 'skip' || !validUUID(command.requestID) || requests.has(command.requestID) ||
          !Number.isInteger(command.tabID) || !validID(command.videoID) || !validUUID(command.documentID) ||
          command.expiresAt * 1000 <= Date.now() || command.expiresAt * 1000 > Date.now() + 4000) return;
      requests.add(command.requestID);
      if (requests.size > 64) requests.delete(requests.values().next().value);
      let success = false, reason = 'tab-changed';
      try {
        const state = states.get(command.tabID), tab = await chrome.tabs.get(command.tabID);
        if (state && Date.now() - state.time < 3000 && state.videoID === command.videoID &&
            state.documentID.toLowerCase() === command.documentID.toLowerCase() && state.skippable && youtubeWatch(tab.url) && new URL(tab.url).searchParams.get('v') === command.videoID) {
          const reliable = await chrome.permissions.contains({ permissions: ['debugger'] });
          const result = reliable ? await NotchTrustedSkip.run({ ...command, browserDocumentID: state.browserDocumentID }) :
            await chrome.tabs.sendMessage(command.tabID, command, { frameId: 0 });
          success = result?.success === true;
          reason = success ? 'skipped' : (reliable ? result?.reason || 'click-not-confirmed' : 'permission-required');
        }
      } catch { reason = 'content-unavailable'; }
      port?.postMessage({ kind: 'result', requestID: command.requestID, success, reason });
      sendState();
    });
  } catch { port = undefined; }
}
async function sendState() {
  if (sending) return;
  sending = true;
  try {
    const audible = await chrome.tabs.query({ audible: true });
    for (const [id, state] of states) if (Date.now() - state.time > 3000) states.delete(id);
    const tabs = [...states.entries()].slice(0, 32).map(([tabID, state]) => ({
      tabID, videoID: state.videoID, documentID: state.documentID, title: state.title,
      audible: audible.some(t => t.id === tabID), playing: state.playing, skippable: state.skippable
    }));
    port?.postMessage({ kind: 'state', tabs, otherAudibleCount: audible.filter(t => !tabs.some(s => s.tabID === t.id)).length });
  } catch { /* Native host disconnected. */ } finally { sending = false; }
}
async function receiveStatus(message, sender) {
  const tabID = sender.tab.id, revision = Symbol();
  revisions.set(tabID, revision);
  const s = message.state;
  try {
    // MessageSender.url can retain the URL where a content script was injected.
    // tabs.get supplies Chrome's current URL after YouTube's same-document navigation.
    const tab = await chrome.tabs.get(tabID);
    if (revisions.get(tabID) !== revision) return;
    if (youtubeWatch(tab.url) && s && validID(s.videoID) && new URL(tab.url).searchParams.get('v') === s.videoID && validUUID(s.documentID) &&
        typeof s.title === 'string' && s.title.length <= 400 && typeof s.skippable === 'boolean' && typeof s.playing === 'boolean') {
      states.set(tabID, { videoID: s.videoID, documentID: s.documentID, title: s.title,
        skippable: s.skippable, playing: s.playing, time: Date.now(),
        browserDocumentID: validUUID(sender.documentId) ? sender.documentId : undefined });
    } else states.delete(tabID);
  } catch { if (revisions.get(tabID) === revision) states.delete(tabID); }
  await sendState();
}
chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (sender.frameId !== 0 || !sender.tab || sender.id !== chrome.runtime.id || message?.kind !== 'status') return;
  try { if (new URL(sender.url).origin !== 'https://www.youtube.com') return; } catch { return; }
  receiveStatus(message, sender).finally(() => reply());
  return true;
});
chrome.tabs.onRemoved.addListener(id => { states.delete(id); revisions.delete(id); sendState(); });
chrome.alarms.onAlarm.addListener(() => { connect(); sendState(); });
chrome.alarms.create('reconnect', { periodInMinutes: 0.5 });
setInterval(sendState, 1000);
connect();
