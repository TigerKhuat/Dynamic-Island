chrome.permissions.contains({ permissions: ['debugger'] }).then(enabled => {
  document.getElementById('status').textContent = enabled ? 'Ready for Skip Ad from Notch' : 'Debugger permission is unavailable';
});
