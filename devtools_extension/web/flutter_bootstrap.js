{{flutter_js}}
{{flutter_build_config}}

// Load the renderer from this folder, so that the extension works offline.
// Only the variant for all browsers is included to keep the package small.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: 'canvaskit/',
    canvasKitVariant: 'full',
  },
});
