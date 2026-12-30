#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Puncta.app"
DIST="$ROOT/dist"

"$ROOT/scripts/build.sh"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
NAME="Puncta-$VERSION-macOS-arm64.dmg"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/Puncta-package.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/volume" "$DIST"
ditto "$APP" "$STAGING/volume/Puncta.app"
ln -s /Applications "$STAGING/volume/Applications"
hdiutil create -quiet -ov -volname "Puncta $VERSION" -srcfolder "$STAGING/volume" -format UDZO "$STAGING/$NAME"
hdiutil verify -quiet "$STAGING/$NAME"
mv "$STAGING/$NAME" "$DIST/$NAME"
(cd "$DIST" && shasum -a 256 "$NAME" > "$NAME.sha256")
echo "$DIST/$NAME"
