#!/bin/sh
# Builds devtools_extension into extension/devtools/build, which is published
# with the package.
set -eu
cd "$(dirname "$0")/../devtools_extension"

flutter pub get
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run

# The extension loads only canvaskit.js and canvaskit.wasm, see
# web/flutter_bootstrap.js. Everything else would only enlarge the package.
target=../extension/devtools/build
rm -rf "$target"
cp -R build/web "$target"
find "$target/canvaskit" -type f \
  ! -path "$target/canvaskit/canvaskit.js" \
  ! -path "$target/canvaskit/canvaskit.wasm" -delete
find "$target/canvaskit" -type d -empty -delete
rm -f "$target/flutter.js" "$target/flutter_service_worker.js" \
  "$target/.last_build_id"

flutter pub run devtools_extensions validate --package=..
du -sh "$target"
