#!/bin/bash
# Build the unsigned AniBee IPA on your own Mac (Apple silicon).
# Same steps as .github/workflows/ios.yml / codemagic.yaml.
# Needs: Xcode, Go, CocoaPods, Flutter (see README steps in chat).
# Result: AniBee-<version>-unsigned.ipa in this folder.
set -euo pipefail
cd "$(dirname "$0")"

export PATH="$PATH:$(go env GOPATH)/bin"

echo "== 1/4 Go torrent engine (gomobile) =="
# Rebuild the engine only when engine/ changed since the last build.
ENGINE_HASH=$(find engine -type f -print0 | sort -z | xargs -0 shasum | shasum | cut -d ' ' -f 1)
STAMP=ios/EnginePackage/.engine_hash
if [ -d ios/EnginePackage/Engine.xcframework ] && [ "$(cat "$STAMP" 2>/dev/null)" = "$ENGINE_HASH" ]; then
  echo "Engine unchanged, skipping."
else
  go install golang.org/x/mobile/cmd/gomobile@latest
  go install golang.org/x/mobile/cmd/gobind@latest
  rm -rf ios/EnginePackage/Engine.xcframework
  (
    cd engine
    gomobile bind -target=ios/arm64 -iosversion=15.6 \
      -tags "nosqlite nowebtorrent purego_utp" -ldflags="-s -w" \
      -o ../ios/EnginePackage/Engine.xcframework .
  )
  echo "$ENGINE_HASH" > "$STAMP"
fi

echo "== 2/4 Flutter dependencies =="
flutter pub get

echo "== 3/4 Flutter iOS build (no codesign) =="
flutter build ios --release --no-codesign
test -d build/ios/iphoneos/Runner.app/Frameworks/Engine.framework

echo "== 4/4 Packaging IPA =="
VERSION=$(grep '^version:' pubspec.yaml | cut -d ' ' -f 2 | cut -d '+' -f 1)
rm -rf Payload "AniBee-${VERSION}-unsigned.ipa"
mkdir Payload
cp -R build/ios/iphoneos/Runner.app Payload/
zip -qr "AniBee-${VERSION}-unsigned.ipa" Payload
rm -rf Payload
echo
echo "Gotovo: $(pwd)/AniBee-${VERSION}-unsigned.ipa"
