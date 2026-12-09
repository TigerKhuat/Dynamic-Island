const HOST = 'com.tigerkhuat.notch.youtube';
const states = new Map(), requests = new Set();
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
      let success = false;
      try {
        const state = states.get(command.tabID), tab = await chrome.tabs.get(command.tabID);
        if (state && Date.now() - state.time < 3000 && state.videoID === command.videoID &&
            state.documentID.toLowerCase() === command.documentID.toLowerCase() && state.skippable && youtubeWatch(tab.url)) {
          const result = await chrome.tabs.sendMessage(command.tabID, command, { frameId: 0 });
          success = result?.success === true;
        }
      } catch { /* Closed/reloaded tab; fail without changing focus. */ }
      port?.postMessage({ kind: 'result', requestID: command.requestID, success });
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
chrome.runtime.onMessage.addListener((message, sender) => {
  if (sender.frameId !== 0 || !sender.tab || sender.id !== chrome.runtime.id || message?.kind !== 'status') return;
  if (!youtubeWatch(sender.url)) { states.delete(sender.tab.id); sendState(); return; }
  const s = message.state;
  if (s && validID(s.videoID) && new URL(sender.url).searchParams.get('v') === s.videoID && validUUID(s.documentID) &&
      typeof s.title === 'string' && s.title.length <= 400 && typeof s.skippable === 'boolean' && typeof s.playing === 'boolean') {
    states.set(sender.tab.id, { ...s, time: Date.now() });
  } else states.delete(sender.tab.id);
  sendState();
});
chrome.tabs.onRemoved.addListener(id => { states.delete(id); sendState(); });
chrome.alarms.onAlarm.addListener(() => { connect(); sendState(); });
chrome.alarms.create('reconnect', { periodInMinutes: 0.5 });
setInterval(sendState, 1000);
connect();
