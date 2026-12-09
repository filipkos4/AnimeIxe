#!/bin/bash
# Publish the current version as a GitHub Release with the IPA attached.
# Needs the GitHub CLI once: brew install gh && gh auth login
# Builds the IPA first if it is not there yet. Release notes come from
# release_notes/v<version>.md when that file exists.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(grep '^version:' pubspec.yaml | cut -d ' ' -f 2 | cut -d '+' -f 1)
TAG="v${VERSION}"
IPA="Yoru-${VERSION}-unsigned.ipa"
NOTES="release_notes/${TAG}.md"

if ! command -v gh >/dev/null 2>&1; then
  echo "Nema gh. Pokreni jednom: brew install gh && gh auth login"
  exit 1
fi

if [ ! -f "$IPA" ]; then
  echo "== Nema $IPA, radim build =="
  ./build_ipa_mac.sh
fi

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "== $TAG već postoji, zamjenjujem IPA =="
  gh release upload "$TAG" "$IPA" --clobber
else
  echo "== Objavljujem $TAG =="
  if [ -f "$NOTES" ]; then
    gh release create "$TAG" "$IPA" --title "Yoru $VERSION" --notes-file "$NOTES"
  else
    gh release create "$TAG" "$IPA" --title "Yoru $VERSION" --generate-notes
  fi
fi

echo
echo "Gotovo: $(gh release view "$TAG" --json url -q .url)"
