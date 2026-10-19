(function () {
  'use strict';
  const root = document.getElementById('smartify-iphone-demo');
  if (root?.dataset.ready !== 'true') {
    const message = document.getElementById('sf-boot');
    if (message) message.textContent = 'Smartify could not load. Reload this page, or download the complete demo folder again.';
    return;
  }
  // HTTP LAN and direct-file demos remain fully usable without offline caching.
  if (location.protocol !== 'file:' && window.isSecureContext && 'serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js', { scope: './', updateViaCache: 'none' }).catch(() => {});
  }
})();
