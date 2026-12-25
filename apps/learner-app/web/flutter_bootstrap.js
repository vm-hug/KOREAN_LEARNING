{{flutter_js}}
{{flutter_build_config}}

// index.html registers offline-worker.js for this app.
_flutter.loader.load({
  config: { canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href },
});
