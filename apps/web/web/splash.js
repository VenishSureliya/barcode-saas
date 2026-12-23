// Removes the static HTML launch screen once Flutter paints its first frame.
//
// The fade is short and respects the browser's reduced-motion preference. The
// script is external because the app's CSP allows no inline scripts.
(function () {
  var splash = document.getElementById('gstock-splash');
  if (!splash) return;

  function remove() {
    if (splash && splash.parentNode) splash.parentNode.removeChild(splash);
  }

  window.addEventListener(
    'flutter-first-frame',
    function () {
      var reduce =
        window.matchMedia &&
        window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      if (reduce) {
        remove();
        return;
      }
      splash.classList.add('is-hidden');
      var done = false;
      function finish() {
        if (done) return;
        done = true;
        remove();
      }
      splash.addEventListener('transitionend', finish, { once: true });
      window.setTimeout(finish, 400);
    },
    { once: true }
  );
})();
