import AppKit
import Carbon.HIToolbox
import SwiftUI

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: Any = "") {
    print(ok ? "ok   " : "FAIL ", name, ok ? "" : detail)
    if !ok { failures += 1 }
}
func near(_ a: CGRect, _ b: CGRect, _ t: CGFloat = 2) -> Bool {
    abs(a.minX - b.minX) <= t && abs(a.minY - b.minY) <= t && abs(a.width - b.width) <= t && abs(a.height - b.height) <= t
}

let a = CGRect(x: 0, y: 30, width: 3440, height: 1410), b = CGRect(x: -2560, y: 100, width: 2560, height: 1570)
let left = Geometry.fraction(CGRect(x: 0, y: 0, width: 0.5, height: 1), of: a)
check("left half stays left half", near(Geometry.transfer(left, from: a, to: b, resizable: true),
                                        CGRect(x: -2560, y: 100, width: 1280, height: 1570)))
let fixed = CGRect(x: 3040, y: 1040, width: 400, height: 400)
check("fixed-size window keeps size and corner", near(Geometry.transfer(fixed, from: a, to: b, resizable: false),
                                                      CGRect(x: -400, y: 1270, width: 400, height: 400)))
check("picks display with most overlap", Geometry.displayIndex(for: CGRect(x: -100, y: 200, width: 900, height: 500), in: [b, a]) == 1)
check("off-screen window finds nearest", Geometry.displayIndex(for: CGRect(x: -5000, y: 200, width: 90, height: 50), in: [b, a]) == 0)

let app = NSApplication.shared
let keys = HotKeys { _ in }
check("all shortcuts register", keys.register(shortcuts.map(\.defaultCombo)).isEmpty)
keys.unregisterAll()

func press(_ key: Int, _ flags: NSEvent.ModifierFlags) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(key))!
}
let suite = "local.windowhop.tests"
let defaults = UserDefaults(suiteName: suite)!
defaults.removePersistentDomain(forName: suite)
let store = ShortcutStore(defaults: defaults)
check("starts with defaults", store.combos == shortcuts.map(\.defaultCombo))
check("displays combo", store.combos[0]?.display == "⌃⌥←" && store.combos[10]?.display == "⌃⌥⌘M", store.combos[10]?.display ?? "nil")
store.recording = 1
store.record(press(kVK_ANSI_N, []))
check("rejects a key without modifiers", store.recording == 1 && store.message != nil)
store.record(press(kVK_ANSI_N, [.control, .command]))
check("records a new combo", store.recording == nil && store.combos[1]?.display == "⌃⌘N")
store.recording = 0
store.record(press(kVK_ANSI_N, [.control, .command]))
check("reusing a combo takes it from the other action", store.combos[0]?.display == "⌃⌘N" && store.combos[1] == nil && store.message != nil)
store.recording = 2
store.record(press(kVK_Escape, []))
check("Esc cancels", store.recording == nil && store.combos[2] == shortcuts[2].defaultCombo)
store.recording = 2
store.record(press(kVK_Delete, []))
check("Delete clears", store.recording == nil && store.combos[2] == nil)
store.recording = 3
store.record(press(kVK_F5, []))
check("function keys work alone", store.combos[3]?.display == "F5")
check("changes survive relaunch", ShortcutStore(defaults: defaults).combos == store.combos)
if CommandLine.arguments.count > 1 {
    store.recording = 4
    let host = NSHostingView(rootView: SettingsView(store: store))
    host.frame.size = host.fittingSize
    let shot = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
    shot.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    store.recording = nil
}
store.restoreDefaults()
check("restore defaults", ShortcutStore(defaults: defaults).combos == shortcuts.map(\.defaultCombo))
defaults.removePersistentDomain(forName: suite)
guard AXIsProcessTrusted() else {
    print("SKIPPED live window tests: the app running this script needs Accessibility access")
    exit(failures == 0 ? 0 : 1)
}
app.setActivationPolicy(.accessory)
func spin(_ s: Double = 0.4) { RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }
func makeWindow(_ style: NSWindow.StyleMask) -> NSWindow {
    let w = NSWindow(contentRect: NSRect(x: 200, y: 300, width: 700, height: 450), styleMask: style, backing: .buffered, defer: false)
    w.title = "WindowHop test"
    w.isReleasedWhenClosed = false
    w.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    spin()
    return w
}
func axFrame(_ w: NSWindow) -> CGRect {
    CGRect(x: w.frame.minX, y: NSScreen.screens[0].frame.maxY - w.frame.maxY, width: w.frame.width, height: w.frame.height)
}

print("accessibility trusted:", AXIsProcessTrusted(), " displays:", WindowMover.displays())
let mover = WindowMover(), pid = getpid(), displays = WindowMover.displays()
let w = makeWindow([.titled, .resizable, .closable])
let start = axFrame(w)
func act(_ x: Action) -> Bool { let r = mover.perform(x, pid: pid); spin(); return r }

let home = Geometry.displayIndex(for: start, in: displays)!
if displays.count > 1 {
    let next = displays[(home + 1) % displays.count]
    check("live: next display", act(.nextDisplay) && near(axFrame(w), Geometry.transfer(start, from: displays[home], to: next, resizable: true)), axFrame(w))
    check("live: previous display returns", act(.previousDisplay) && near(axFrame(w), start, 3), axFrame(w))
    for s in shortcuts {
        guard case .fill(let u) = s.action else { continue }
        check("live: \(s.title)", act(s.action) && near(axFrame(w), Geometry.fraction(u, of: displays[home])), axFrame(w))
        check("live: \(s.title) on other display", act(.nextDisplay) && near(axFrame(w), Geometry.fraction(u, of: next)), axFrame(w))
        _ = act(.previousDisplay)
    }
}
check("live: snap back", act(.snapBack) && near(axFrame(w), start, 3), axFrame(w))
w.close()

let f = makeWindow([.titled])
let size = f.frame.size
if displays.count > 1 {
    check("live: fixed-size window moves, same size", act(.nextDisplay) && f.frame.size == size
        && Geometry.displayIndex(for: axFrame(f), in: displays) == (home + 1) % displays.count, axFrame(f))
}
f.close()

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
