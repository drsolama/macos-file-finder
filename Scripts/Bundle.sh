#!/bin/sh
# Stage outside synced folders, which may add Finder metadata during signing.
set -eu
name="$1"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
bundle="$stage/$name.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "build/$name" "$bundle/Contents/MacOS/$name"
cp Scripts/Info.plist "$bundle/Contents/Info.plist"
iconutil -c icns build/AppIcon.iconset -o "$bundle/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
ditto -c -k --norsrc --keepParent "$bundle" "build/$name.zip"
ditto --norsrc "$bundle" "build/$name.app"
