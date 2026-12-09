const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

function fixture({ allowed = true, currentURL = 'https://www.youtube.com/watch?v=abcdefghijk', point, attachFails = false,
    navigateAfterAttach = false, pointMoves = false, confirmation = true, releaseFails = false, messageFails = false } = {}) {
  const calls = [];
  let attached = false, prepares = 0, releases = 0;
  const command = { kind: 'skip', requestID: crypto.randomUUID(), tabID: 9, videoID: 'abcdefghijk', documentID: crypto.randomUUID(), expiresAt: Date.now()/1000+3 };
  const sandbox = { Date, URL, Number, setTimeout, clearTimeout, chrome: {
    permissions: { contains: async () => allowed },
    tabs: {
      get: async id => { calls.push(['get', id]); return { url: attached && navigateAfterAttach ? 'https://example.com/' : currentURL }; },
      sendMessage: async (id, message, options) => {
        calls.push(['message', id, message.kind, options]);
        if (messageFails) throw Error('Could not establish connection. Receiving end does not exist.');
        if (message.kind === 'prepareSkip') {
          prepares++;
          return point || { ready: true, x: pointMoves && prepares > 1 ? 201 : 200, y: 250, viewportWidth: 1000, viewportHeight: 800 };
        }
        return { success: confirmation };
      }
    },
    debugger: {
      attach: async (target, version) => { calls.push(['attach', target, version]); if (attachFails) throw Error('Already debugging'); attached = true; },
      sendCommand: async (target, method, params) => { calls.push(['input', target, method, params]);
        if (releaseFails && params.type === 'mouseReleased' && ++releases === 1) throw Error('temporary failure'); },
      detach: async target => { calls.push(['detach', target]); attached = false; }
    }
  } };
  vm.createContext(sandbox); vm.runInContext(fs.readFileSync(path.join(__dirname, '../../BrowserExtension/trusted-skip.js'), 'utf8'), sandbox);
  return { command, calls, run: overrides => sandbox.NotchTrustedSkip.run({ ...command, ...overrides }) };
}
test('one explicit request sends one click only to the matched tab then detaches', async () => {
  const f = fixture(), result = await f.run();
  assert.equal(result.success, true);
  const input = f.calls.filter(c => c[0] === 'input');
  assert.deepEqual(input.map(c => c[3].type), ['mouseMoved', 'mousePressed', 'mouseReleased']);
  assert.ok(input.every(c => c[1].tabId === 9 && c[2] === 'Input.dispatchMouseEvent' && c[3].x === 200 && c[3].y === 250));
  assert.equal(f.calls.filter(c => c[0] === 'detach').length, 1);
  assert.equal(f.calls.filter(c => c[0] === 'message' && c[2] === 'prepareSkip').length, 2);
});
for (const config of [{ allowed: false }, { currentURL: 'https://example.com/' },
  { currentURL: 'https://www.youtube.com/watch?v=otherVideo1' }, { attachFails: true }]) {
  test(`never clicks without permission/matching tab: ${JSON.stringify(config)}`, async () => {
    const f = fixture(config); assert.equal((await f.run()).success, false);
    assert.equal(f.calls.filter(c => c[0] === 'input').length, 0);
    if (config.attachFails) assert.equal(f.calls.filter(c => c[0] === 'detach').length, 0);
  });
}
for (const config of [{ navigateAfterAttach: true }, { pointMoves: true },
  { point: { ready: true, x: Infinity, y: 20, viewportWidth: 1000, viewportHeight: 800 } },
  { point: { ready: true, x: 1001, y: 20, viewportWidth: 1000, viewportHeight: 800 } }, { point: { ready: false } }]) {
  test(`unsafe DOM changes never press a mouse button: ${JSON.stringify(config)}`, async () => {
    const f = fixture(config); assert.equal((await f.run()).success, false);
    assert.equal(f.calls.filter(c => c[0] === 'input' && c[3].type === 'mousePressed').length, 0);
    assert.equal(f.calls.filter(c => c[0] === 'detach').length, 1);
  });
}
test('does not report success unless content confirms the ad changed', async () => {
  const f = fixture({ confirmation: false }); assert.equal((await f.run()).success, false);
  assert.equal(f.calls.filter(c => c[0] === 'detach').length, 1);
});
test('releases a pressed mouse after an error, detaches, never presses twice', async () => {
  const f = fixture({ releaseFails: true }); assert.equal((await f.run()).success, false);
  assert.equal(f.calls.filter(c => c[0] === 'input' && c[3].type === 'mousePressed').length, 1);
  assert.equal(f.calls.filter(c => c[0] === 'input' && c[3].type === 'mouseReleased').length, 2);
  assert.equal(f.calls.filter(c => c[0] === 'detach').length, 1);
});
test('expired native command cannot attach or click', async () => {
  const f = fixture(); assert.equal((await f.run({ expiresAt: 0 })).success, false);
  assert.equal(f.calls.length, 0);
});

test('routes commands to the exact Chrome document when available', async () => {
  const f = fixture(), documentId = crypto.randomUUID();
  assert.equal((await f.run({ browserDocumentID: documentId })).success, true);
  const messages = f.calls.filter(c => c[0] === 'message');
  assert.ok(messages.every(c => c[3].documentId === documentId && !('frameId' in c[3])));
});
test('message failures report the precise stage and detach without clicking', async () => {
  const f = fixture({ messageFails: true }), result = await f.run();
  assert.equal(result.success, false);
  assert.match(result.reason, /^prepare:Could not establish connection/);
  assert.ok(Buffer.byteLength(result.reason) <= 80);
  assert.equal(f.calls.filter(c => c[0] === 'input').length, 0);
  assert.equal(f.calls.filter(c => c[0] === 'detach').length, 1);
});
