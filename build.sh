#!/bin/bash
# Builds WindowHop.app and installs it to ~/Applications. Pass --build-only to skip installing.
set -euo pipefail
cd "$(dirname "$0")"
app=build/WindowHop.app
rm -rf "$app" && mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Icon/AppIcon.icns "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$app/Contents/MacOS/WindowHop"
codesign --force --sign - "$app"
[[ "${1:-}" == --build-only ]] && exit 0
dest="$HOME/Applications/WindowHop.app"
mkdir -p "$HOME/Applications"
pkill -x WindowHop || true
rm -rf "$dest" && cp -R "$app" "$dest"
echo "Installed $dest"
