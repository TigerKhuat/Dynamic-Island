/* Chrome debugger transport. One explicit native request, one YouTube button,
   one click sequence. Never activates a tab or accepts arbitrary debugger commands. */
(() => {
  function currentWatch(url, videoID) {
    try { const u = new URL(url); return u.origin === 'https://www.youtube.com' && u.pathname === '/watch' && u.searchParams.get('v') === videoID; } catch { return false; }
  }
  function validPoint(point) {
    return point && point.ready === true && [point.x, point.y, point.viewportWidth, point.viewportHeight].every(Number.isFinite) &&
      point.x > 0 && point.y > 0 && point.x < point.viewportWidth && point.y < point.viewportHeight &&
      point.viewportWidth < 20000 && point.viewportHeight < 20000;
  }
  async function run(command) {
    const target = { tabId: command.tabID };
    let attached = false, pressed = false, point, timeout, phase = 'tab-check';
    const messageOptions = typeof command.browserDocumentID === 'string' && /^[0-9a-f-]{36}$/i.test(command.browserDocumentID)
      ? { documentId: command.browserDocumentID } : { frameId: 0 };
    const live = () => Number.isFinite(command.expiresAt) && command.expiresAt * 1000 > Date.now();
    try {
      if (!live() || !currentWatch((await chrome.tabs.get(command.tabID)).url, command.videoID)) return { success: false, reason: 'tab-changed' };
      if (!await chrome.permissions.contains({ permissions: ['debugger'] })) return { success: false, reason: 'permission-required' };
      phase = 'attach';
      await chrome.debugger.attach(target, '1.3');
      attached = true;
      // Detach even if Chrome stops responding during an operation.
      timeout = setTimeout(() => { chrome.debugger.detach(target).catch(() => {}); }, Math.max(1, Math.min(2800, command.expiresAt * 1000 - Date.now())));
      // Attaching can change the viewport. Obtain the actual button position afterward.
      if (!live() || !currentWatch((await chrome.tabs.get(command.tabID)).url, command.videoID)) return { success: false, reason: 'tab-changed' };
      phase = 'prepare';
      point = await chrome.tabs.sendMessage(command.tabID, { ...command, kind: 'prepareSkip' }, messageOptions);
      if (!live() || !validPoint(point)) return { success: false, reason: 'not-skippable' };
      phase = 'move';
      await chrome.debugger.sendCommand(target, 'Input.dispatchMouseEvent', { type: 'mouseMoved', x: point.x, y: point.y });
      // Recheck the DOM and URL immediately before pressing; never click stale coordinates.
      phase = 'recheck';
      const next = await chrome.tabs.sendMessage(command.tabID, { ...command, kind: 'prepareSkip' }, messageOptions);
      if (!live() || !validPoint(next) || next.x !== point.x || next.y !== point.y ||
          !currentWatch((await chrome.tabs.get(command.tabID)).url, command.videoID)) return { success: false, reason: 'tab-changed' };
      phase = 'press';
      await chrome.debugger.sendCommand(target, 'Input.dispatchMouseEvent', { type: 'mousePressed', x: point.x, y: point.y, button: 'left', buttons: 1, clickCount: 1 });
      pressed = true;
      phase = 'release';
      await chrome.debugger.sendCommand(target, 'Input.dispatchMouseEvent', { type: 'mouseReleased', x: point.x, y: point.y, button: 'left', buttons: 0, clickCount: 1 });
      pressed = false;
      phase = 'confirm';
      const result = await chrome.tabs.sendMessage(command.tabID, { ...command, kind: 'confirmSkip' }, messageOptions);
      return { success: result?.success === true, reason: result?.success === true ? 'skipped' : 'click-not-confirmed' };
    } catch (error) {
      // Private native-host diagnostics, bounded to the protocol's 80-byte limit.
      const detail = String(error?.message || error).replace(/[^\x20-\x7e]/g, '?').slice(0, 58);
      return { success: false, reason: `${phase}:${detail}`.slice(0, 80) };
    } finally {
      clearTimeout(timeout);
      if (pressed && point) {
        try { await chrome.debugger.sendCommand(target, 'Input.dispatchMouseEvent', { type: 'mouseReleased', x: point.x, y: point.y, button: 'left', buttons: 0, clickCount: 1 }); } catch { /* Tab closed. */ }
      }
      if (attached) { try { await chrome.debugger.detach(target); } catch { /* Already detached or tab closed. */ } }
    }
  }
  globalThis.NotchTrustedSkip = { run };
})();
