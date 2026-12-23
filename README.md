<img src="Icon/logo.png" width="128" alt="WindowHop logo: a window with rabbit ears">

# WindowHop

Native Apple Silicon menu bar app that replaces SizeUp. Starts with SizeUp 1.7.4's default shortcuts; change them from the menu bar icon under Settings…

## Install

Needs an Apple Silicon Mac on macOS 14 or later.

1. Download `WindowHop.zip` from the [latest release](https://github.com/gfranks/WindowHop/releases/latest), unzip it and move the app to Applications.
2. Open it. The app isn't notarized by Apple, so macOS blocks it the first time: go to System Settings → Privacy & Security and click **Open Anyway**.
3. Turn on WindowHop in System Settings → Privacy & Security → Accessibility.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌃⌥ ← / → | Move window to previous / next display |
| ⌃⌥⌘ ← → ↑ ↓ | Left / right / top / bottom half |
| ⌃⌥⇧ ← ↑ ↓ → | Upper left / upper right / lower left / lower right |
| ⌃⌥⌘ M | Fill screen |
| ⌃⌥⌘ C | Center |
| ⌃⌥⌘ / | Snap back to the frame before the first shortcut |

## Drag to snap

Turn on **Snap windows dragged to a screen edge** in Settings…, then drop a window on an edge:

| Drop at | Result |
| --- | --- |
| Left / right / bottom edge | Left / right / bottom half |
| Top edge | Fill screen |
| Corner | That quarter |

A preview shows where the window will land. macOS 15 and later tile dragged windows too, so turn off the
"Drag windows to…" tiling options in System Settings → Desktop & Dock, or both will act on the same drag.

## Keep windows on their display

Displays often disconnect for a moment while waking, and macOS moves their windows to another display.
Turn on **Put windows back when displays wake or reconnect** in Settings… to have them returned a few seconds later.
It covers windows on the Spaces that are showing, not minimized or full screen ones.
To see what it moved: `log show --last 1h --predicate 'subsystem == "local.windowhop"'`.

A beep means the window can't be moved (for example, it is in native full screen).

- `./build.sh` builds and installs to `~/Applications/WindowHop.app`.
- The logo is drawn by `Icon/make.swift`. To regenerate it:
  `swift Icon/make.swift build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o Icon/AppIcon.icns`
- `./test.sh` runs the tests. The live window tests need Accessibility access for the terminal app you run them from.
- Quit SizeUp while WindowHop is running, or both apps will act on the same shortcuts.
- Hotkeys are saved in the `local.windowhop` defaults domain and survive rebuilds.

The app is ad-hoc signed, so macOS drops its Accessibility access after a rebuild that changes the code.
Run `tccutil reset Accessibility local.windowhop`, reopen the app and grant access again.

Not included: SizeUp's Spaces shortcuts (macOS has no public API for moving windows between Spaces),
margins and custom partition sizes.

## License

[MIT](LICENSE)
