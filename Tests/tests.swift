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

let screen = CGRect(x: -2560, y: 100, width: 2560, height: 1600)
func zone(_ x: CGFloat, _ y: CGFloat) -> CGRect? { Geometry.dragZone(at: CGPoint(x: screen.minX + x, y: screen.minY + y), in: screen) }
check("drag zone: middle is none", zone(1280, 800) == nil && zone(20, 800) == nil && zone(60, 60) == nil)
check("drag zone: sides", zone(0, 800) == CGRect(x: 0, y: 0, width: 0.5, height: 1) && zone(2560, 800) == CGRect(x: 0.5, y: 0, width: 0.5, height: 1))
check("drag zone: top and bottom", zone(1280, 0) == CGRect(x: 0, y: 0, width: 1, height: 1) && zone(1280, 1600) == CGRect(x: 0, y: 0.5, width: 1, height: 0.5))
check("drag zone: corners", zone(0, 50) == CGRect(x: 0, y: 0, width: 0.5, height: 0.5) && zone(2500, 0) == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
    && zone(50, 1600) == CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5) && zone(2560, 1550) == CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))

// Two displays, one below the other, with the lower one dropping out the way it does on wake.
let upper = DisplayInfo(uuid: "U", full: CGRect(x: 0, y: 0, width: 3440, height: 1440), usable: CGRect(x: 0, y: 30, width: 3440, height: 1410))
let lower = DisplayInfo(uuid: "L", full: CGRect(x: 518, y: 1440, width: 2560, height: 1600), usable: CGRect(x: 518, y: 1470, width: 2560, height: 1570))
let term = WindowInfo(id: 1, pid: 1, app: "Term", frame: CGRect(x: 518, y: 1470, width: 2560, height: 506))
let web = WindowInfo(id: 2, pid: 2, app: "Web", frame: CGRect(x: 0, y: 30, width: 1720, height: 1331))
func at(_ w: WindowInfo, _ x: CGFloat, _ y: CGFloat) -> WindowInfo {
    WindowInfo(id: w.id, pid: w.pid, app: w.app, frame: CGRect(x: x, y: y, width: w.frame.width, height: w.frame.height))
}
final class FakeDesk {
    var displays = [upper, lower], windows = [term, web], queue: [(Double, () -> Void)] = [], now = 0.0, moved = 0
    lazy var keeper: LayoutKeeper = {
        let k = LayoutKeeper(mover: WindowMover())
        k.displays = { self.displays }
        k.windows = { self.windows }
        k.schedule = { self.queue.append((self.now + $0, $1)) }
        k.restore = { w, target, _ in
            self.moved += 1
            self.windows = self.windows.map { $0.id == w.id ? WindowInfo(id: w.id, pid: w.pid, app: w.app, frame: target) : $0 }
            return true
        }
        k.begin()
        return k
    }()
    func advance(_ s: Double) {
        now += s
        let due = queue.filter { $0.0 <= now }
        queue.removeAll { $0.0 <= now }
        due.sorted { $0.0 < $1.0 }.forEach { $0.1() }
    }
}
var desk = FakeDesk()
desk.keeper.displaysSlept()
desk.keeper.displaysWoke()
for _ in 1...3 {
    desk.displays = [upper]; desk.windows = [at(term, 0, 30), web]; desk.keeper.displaysChanged(); desk.advance(1); desk.keeper.tick()
    desk.displays = [upper, lower]; desk.keeper.displaysChanged(); desk.advance(1); desk.keeper.tick()
}
check("layout: waits while a display flaps", desk.moved == 0)
desk.advance(3)
check("layout: window returns to its display", desk.windows == [term, web] && desk.moved == 1, desk.windows)
desk.windows[0] = at(term, 0, 30)
desk.advance(3)
check("layout: puts back a window that moves again late", desk.windows == [term, web])
desk.advance(5)
desk.windows[0] = at(term, 100, 200)
desk.keeper.tick(); desk.advance(20)
check("layout: leaves windows the user moves alone", desk.windows[0] == at(term, 100, 200) && !desk.keeper.settling)
desk.keeper.displaysSlept(); desk.windows[0] = term; desk.keeper.displaysWoke(); desk.advance(3)
check("layout: remembers where the user put it", desk.windows[0].frame.origin == CGPoint(x: 100, y: 200))

desk = FakeDesk()
_ = desk.keeper
desk.displays = [upper]; desk.windows[0] = at(term, 0, 30)
desk.keeper.tick(); desk.advance(60); desk.keeper.tick()
desk.displays = [upper, lower]; desk.keeper.tick(); desk.advance(4)
check("layout: works after a long disconnect and without notifications", desk.windows == [term, web])
desk = FakeDesk()
desk.keeper.displaysSlept(); desk.windows[0] = at(term, 0, 30); desk.keeper.tick(); desk.keeper.displaysChanged(); desk.advance(60)
check("layout: nothing happens while asleep", desk.moved == 0)
let shifted = DisplayInfo(uuid: "L", full: lower.full.offsetBy(dx: -518, dy: 0), usable: lower.usable.offsetBy(dx: -518, dy: 0))
let after = LayoutKeeper.moves(from: LayoutKeeper.spots([term], on: [upper, lower]), windows: [at(term, 0, 30)], displays: [upper, shifted])
check("layout: follows a display that comes back elsewhere", after.first?.1.origin == CGPoint(x: 0, y: 1470))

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
let real = LayoutKeeper(mover: WindowMover())
check("layout: reads the real displays and windows", real.displays().count == NSScreen.screens.count && Set(LayoutKeeper.key(real.displays())).count == NSScreen.screens.count
    && !real.windows().isEmpty && LayoutKeeper.moves(from: LayoutKeeper.spots(real.windows(), on: real.displays()), windows: real.windows(), displays: real.displays()).isEmpty)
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
check("switches start off", !store.dragSnap && !store.keepLayout)
store.keepLayout = true
check("keeping the layout survives relaunch", ShortcutStore(defaults: defaults).keepLayout)
store.dragSnap = true
check("drag snapping survives relaunch", ShortcutStore(defaults: defaults).dragSnap)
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

// Drives the drag handler directly, moving the window the way a real drag would. The pointer is not touched.
let mover = WindowMover()
let snapper = DragSnapper(mover: mover)
var clock = 0.0
func drag(_ window: NSWindow, to end: CGPoint, resize: Bool = false, still: Bool = false, release: Bool = true) -> DragSnapper.Drop? {
    let grab = CGPoint(x: axFrame(window).midX, y: axFrame(window).minY + 10)
    snapper.mouseDown()
    snapper.mouseDragged(to: grab, time: clock)
    for _ in 1...4 {
        clock += 0.1
        if resize { window.setContentSize(NSSize(width: window.frame.width + 20, height: 420)) }
        else if !still { window.setFrameOrigin(NSPoint(x: window.frame.minX + 15, y: window.frame.minY + 5)) }
        spin(0.1)
        snapper.mouseDragged(to: grab, time: clock)
    }
    clock += 0.1
    snapper.mouseDragged(to: end, time: clock)
    spin(0.1)
    let drop = snapper.drop
    if release { snapper.mouseUp() } else { snapper.mouseDown() }
    spin()
    return drop
}
let edge = CGPoint(x: NSScreen.screens[0].frame.minX, y: NSScreen.screens[0].frame.midY)
let probe = makeWindow([.titled, .resizable])
snapper.isTrusted = { true }
check("drag: moving to an edge offers a zone", drag(probe, to: edge, release: false)?.unit == CGRect(x: 0, y: 0, width: 0.5, height: 1))
check("drag: starting a new press clears it", snapper.drop == nil)
check("drag: window that stays put offers nothing", drag(probe, to: edge, still: true, release: false) == nil)
check("drag: resizing offers nothing", drag(probe, to: edge, resize: true, release: false) == nil)
check("drag: mid-screen offers nothing", drag(probe, to: CGPoint(x: edge.x + 500, y: edge.y), release: false) == nil)
snapper.isTrusted = { false }
check("drag: nothing without Accessibility access", drag(probe, to: edge, release: false) == nil)
snapper.isTrusted = { AXIsProcessTrusted() }
probe.close()

guard AXIsProcessTrusted() else {
    print("SKIPPED live window tests: the app running this script needs Accessibility access")
    exit(failures == 0 ? 0 : 1)
}
print("accessibility trusted:", AXIsProcessTrusted(), " displays:", WindowMover.displays())
let pid = getpid(), displays = WindowMover.displays()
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

for (i, s) in NSScreen.screens.enumerated() {
    let full = CGRect(x: s.frame.minX, y: NSScreen.screens[0].frame.maxY - s.frame.maxY, width: s.frame.width, height: s.frame.height)
    let usable = CGRect(x: s.visibleFrame.minX, y: NSScreen.screens[0].frame.maxY - s.visibleFrame.maxY, width: s.visibleFrame.width, height: s.visibleFrame.height)
    for (name, x, y, u) in [("left", full.minX, full.midY, CGRect(x: 0, y: 0, width: 0.5, height: 1)),
                            ("top", full.midX, full.minY, CGRect(x: 0, y: 0, width: 1, height: 1)),
                            ("lower right", full.maxX - 1, full.maxY - 1, CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))] {
        w.setFrame(NSRect(x: 200, y: 300, width: 700, height: 450), display: true)
        spin()
        let before = axFrame(w)
        let drop = drag(w, to: CGPoint(x: x, y: y))
        check("live: drag to \(name) of screen \(i)", drop?.unit == u && near(axFrame(w), Geometry.fraction(u, of: usable)), axFrame(w))
        check("live: snap back after drag to \(name) of screen \(i)", act(.snapBack) && near(axFrame(w), before, 3), axFrame(w))
    }
}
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
