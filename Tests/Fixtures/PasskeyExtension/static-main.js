// The page's main world, from the manifest: wraps whatever get is when it runs.
(() => {
  window.__openbrowserWrapped = (window.__openbrowserWrapped || []).concat("static");
  const previous = navigator.credentials.get.bind(navigator.credentials);
  navigator.credentials.get = (options) => previous(options);
})();
