#!/bin/bash
# Builds WindowHop.app and installs it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"
app=build/WindowHop.app
rm -rf "$app" && mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$app/Contents/MacOS/WindowHop"
codesign --force --sign - "$app"
dest="$HOME/Applications/WindowHop.app"
mkdir -p "$HOME/Applications"
pkill -x WindowHop || true
rm -rf "$dest" && cp -R "$app" "$dest"
echo "Installed $dest"
