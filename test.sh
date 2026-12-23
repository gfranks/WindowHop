#!/bin/bash
# Geometry checks plus a live run that moves a temporary window of its own.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/test
cp Tests/tests.swift build/test/main.swift
swiftc -swift-version 5 Sources/{Geometry,Shortcuts,WindowMover,HotKeys,KeyCombo,ShortcutStore,Settings,DragSnapper,LayoutKeeper}.swift build/test/main.swift -o build/test/run
build/test/run
