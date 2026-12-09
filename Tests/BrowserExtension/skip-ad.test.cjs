const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const source = name => fs.readFileSync(path.join(__dirname, '../../BrowserExtension', name), 'utf8');

function fixture({ ad = true, visible = true, disabled = false, countdown = false, covered = false } = {}) {
  let clicks = 0, active = true, listener, documentID;
  const events = new Map(), intervals = [];
  const button = {
    matches: () => true, disabled, getAttribute: () => null,
    getBoundingClientRect: () => ({ x: 10, y: 20, width: visible ? 100 : 0, height: 30 }),
    contains: () => false, querySelector: () => countdown ? {} : null, textContent: 'Skip Ad', isConnected: true,
    click() { clicks++; active = false; this.isConnected = false; }
  };
  const player = {
    classList: { contains: () => ad && active }, querySelectorAll: () => [button],
    querySelector: () => ({ paused: false, ended: false })
  };
  const sandbox = { console, URL, Date, innerWidth: 1000, innerHeight: 800, crypto: require('node:crypto').webcrypto,
    location: { href: 'https://www.youtube.com/watch?v=abcdefghijk' },
    getComputedStyle: () => ({ display: 'block', visibility: 'visible', pointerEvents: 'auto' }),
    document: { getElementById: () => player, elementFromPoint: () => covered ? {} : button, title: 'Music - YouTube', addEventListener(name, fn) { events.set(name, fn); } },
    chrome: { runtime: { onMessage: { addListener(fn) { listener = fn; } },
      sendMessage(m) { documentID = m.state?.documentID; return Promise.resolve(); } } },
    MutationObserver: class { observe() {} disconnect() {} },
    setTimeout(fn, ms) { if (ms === 150) fn(); return 1; }, setInterval(fn) { intervals.push(fn); }
  };
  vm.createContext(sandbox); vm.runInContext(source('ad-detector.js'), sandbox);
  vm.runInContext(source('content.js'), sandbox);
  return { sandbox, player, clicks: () => clicks, documentID: () => documentID,
    navigate(url) { sandbox.location.href = url; events.get('yt-navigate-start')(); },
    heartbeat() { for (const fn of intervals) fn(); },
    send(kind, overrides = {}) { let result; listener({ kind, documentID: documentID?.toUpperCase(), videoID: 'abcdefghijk', expiresAt: Date.now()/1000+3, ...overrides }, {}, r => { result = r; }); return result; },
    skip(overrides = {}) { return this.send('skip', overrides); } };
}
test('never clicks automatically; one explicit request clicks native control once', () => {
  const f = fixture(); assert.equal(f.clicks(), 0);
  assert.equal(f.skip().success, true); assert.equal(f.clicks(), 1);
  assert.equal(f.skip().success, false); assert.equal(f.clicks(), 1);
});
for (const options of [{ ad: false }, { visible: false }, { disabled: true }, { countdown: true }]) {
  test(`does not skip when unavailable: ${JSON.stringify(options)}`, () => {
    const f = fixture(options); assert.equal(f.skip().success, false); assert.equal(f.clicks(), 0);
  });
}
test('stale document, wrong video and expired request do not click', () => {
  const f = fixture();
  for (const command of [{ documentID: require('node:crypto').randomUUID() }, { videoID: 'other-video' }, { expiresAt: 0 }]) {
    assert.equal(f.skip(command).success, false);
  }
  assert.equal(f.clicks(), 0);
});
test('extension limits host access to YouTube and declares debugger explicitly', () => {
  const m = JSON.parse(source('manifest.json'));
  assert.deepEqual(m.host_permissions, ['https://www.youtube.com/*']);
  assert.deepEqual(m.permissions.sort(), ['alarms', 'debugger', 'nativeMessaging']);
  assert.equal(m.content_scripts[0].all_frames, false);
});

function backgroundFixture() {
  let messageListener, commandListener, count = 0, lastCommand;
  let currentURL = 'https://www.youtube.com/watch?v=abcdefghijk';
  const output = [];
  const port = { onDisconnect: { addListener() {} }, onMessage: { addListener(f) { commandListener = f; } }, postMessage(m) { output.push(m); } };
  const sandbox = { URL, Date, setInterval() {}, importScripts() {}, chrome: {
    permissions: { contains: async () => false },
    runtime: { id: 'fixture', connectNative: () => port, onMessage: { addListener(f) { messageListener = f; } } },
    tabs: { query: async () => [{ id: 7 }], get: async () => ({ url: currentURL }),
      sendMessage: async (_id, command, options) => { count++; lastCommand = { command, options }; return { success: true }; },
      onRemoved: { addListener() {} } },
    alarms: { create() {}, onAlarm: { addListener() {} } }
  } };
  vm.createContext(sandbox); vm.runInContext(source('background.js'), sandbox);
  const documentID = require('node:crypto').randomUUID();
  const sender = { id: 'fixture', frameId: 0, tab: { id: 7 }, url: 'https://www.youtube.com/watch?v=abcdefghijk' };
  const state = { videoID: 'abcdefghijk', documentID, title: 'Music', playing: true, skippable: true };
  return { output, count: () => count, last: () => lastCommand,
    setURL(url) { currentURL = url; },
    status(overrides = {}, stateOverrides = {}) {
      return new Promise(resolve => {
        const pending = messageListener({ kind: 'status', state: { ...state, ...stateOverrides } }, { ...sender, ...overrides }, resolve);
        if (pending !== true) resolve();
      });
    },
    command(overrides = {}) { return commandListener({ kind: 'skip', requestID: require('node:crypto').randomUUID(), tabID: 7,
      videoID: state.videoID, documentID: documentID.toUpperCase(), expiresAt: Date.now()/1000+3, ...overrides }); }
  };
}
test('background routes to main frame once, accepts native UUID casing, returns result', async () => {
  const f = backgroundFixture(); await f.status();
  const requestID = require('node:crypto').randomUUID();
  await f.command({ requestID }); await f.command({ requestID });
  assert.equal(f.count(), 1); assert.equal(f.last().options.frameId, 0);
  assert.ok(f.output.some(m => m.kind === 'result' && m.requestID === requestID && m.success));
});
test('background refuses commands for changed video/document or untrusted frame', async () => {
  const f = backgroundFixture(); await f.status({ frameId: 1 }); await f.command(); assert.equal(f.count(), 0);
  await f.status();
  await f.command({ documentID: require('node:crypto').randomUUID() });
  await f.command({ videoID: 'otherVideo1' });
  await f.command({ expiresAt: 0 });
  assert.equal(f.count(), 0);
});

test('SPA navigation uses current Chrome URL even when sender URL is from original video', async () => {
  const f = backgroundFixture();
  f.setURL('https://www.youtube.com/watch?v=newVideo123');
  await f.status({}, { videoID: 'newVideo123' });
  await f.command({ videoID: 'newVideo123' });
  assert.equal(f.count(), 1);
});
test('SPA navigation from YouTube home and delayed finish still detects the ad', () => {
  const f = fixture();
  const oldDocument = f.documentID();
  f.navigate('https://www.youtube.com/watch?v=newVideo123');
  assert.equal(f.skip({ documentID: oldDocument, videoID: 'newVideo123' }).success, false);
  const newDocument = f.sandbox.NotchAdDetector.skipButton(f.player);
  assert.ok(newDocument);
  // No navigation-finish event: context must nevertheless accept this video's native button.
  // Capture a report after the throttle interval with a controllable clock.
  f.sandbox.Date = class extends Date { static now() { return Date.now() + 1000; } };
  f.heartbeat();
  assert.notEqual(f.documentID(), oldDocument);
  assert.equal(f.skip({ videoID: 'newVideo123' }).success, true);
  assert.equal(f.clicks(), 1);
});
test('stale video state does not override the actual current tab URL', async () => {
  const f = backgroundFixture();
  f.setURL('https://www.youtube.com/watch?v=newVideo123');
  await f.status();
  await f.command();
  assert.equal(f.count(), 0);
});

test('reliable mode prepares only an unobstructed button, without any script click', () => {
  const f = fixture(), requestID = require('node:crypto').randomUUID();
  const point = f.send('prepareSkip', { requestID });
  assert.equal(point.ready, true); assert.equal(point.x, 60); assert.equal(point.y, 35);
  assert.equal(f.clicks(), 0);
  assert.equal(f.send('confirmSkip', { requestID: require('node:crypto').randomUUID() }).success, false);
  assert.equal(f.send('confirmSkip', { requestID }).success, false);
  assert.equal(f.clicks(), 0);
  assert.equal(fixture({ covered: true }).send('prepareSkip', { requestID }).ready, false);
});
