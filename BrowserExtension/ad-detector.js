/* Isolated-world DOM reader. Never seeks, blocks ads, or clicks automatically. */
(() => {
  function skipButton(player) {
    if (!player || !(player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'))) return null;
    for (const node of player.querySelectorAll('.ytp-skip-ad-button, .ytp-ad-skip-button-modern, .ytp-ad-skip-button')) {
      const button = node.matches('button, [role="button"]') ? node : node.querySelector('button, [role="button"]');
      if (!button || button.disabled || button.getAttribute('aria-disabled') === 'true') continue;
      const style = getComputedStyle(button), rect = button.getBoundingClientRect();
      if (style.display === 'none' || style.visibility !== 'visible' || style.pointerEvents === 'none' || rect.width <= 0 || rect.height <= 0) continue;
      // Old YouTube countdown UI can share the outer skip-button class.
      if (button.querySelector('.ytp-ad-skip-button-countdown') || /^\s*\d+\s*$/.test(button.textContent)) continue;
      return button;
    }
    return null;
  }
  globalThis.NotchAdDetector = { skipButton };
})();
