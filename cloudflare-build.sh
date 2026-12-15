#!/usr/bin/env bash
# Builds the Flutter web app on Cloudflare (Workers Builds / Pages), where Flutter is not installed.
# Build command:   bash cloudflare-build.sh
# Output folder:   build/web   (wrangler.jsonc already points at it)
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.35.7}"
FLUTTER_HOME="${HOME}/flutter-${FLUTTER_VERSION}"

if [ ! -x "${FLUTTER_HOME}/bin/flutter" ]; then
  git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "${FLUTTER_HOME}"
fi
export PATH="${FLUTTER_HOME}/bin:${PATH}"
export FLUTTER_SUPPRESS_ANALYTICS=true
export CI=true

flutter --version
flutter config --no-analytics --enable-web >/dev/null
flutter precache --web
flutter pub get
flutter build web --release --no-web-resources-cdn

# Fail the deploy if the loader is missing, instead of publishing a blank site.
test -f build/web/flutter_bootstrap.js
test -f build/web/main.dart.js
echo "Web build ready in build/web"
