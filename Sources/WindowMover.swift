import AppKit
import ApplicationServices

/// Private, but the only way to tell apart two windows of one app with the same frame.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

final class WindowMover {
    private struct History { let window: AXUIElement; let original: CGRect; let last: CGRect }
    private var history: [History] = []

    /// Returns false when there was nothing to move or the window refused.
    @discardableResult
    func perform(_ action: Action, pid: pid_t? = nil) -> Bool {
        guard let pid = pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let window = element(app, kAXFocusedWindowAttribute) ?? element(app, kAXMainWindowAttribute),
              let current = frame(of: window),
              bool(window, "AXFullScreen") != true else { return false }

        let displays = Self.displays()
        guard let index = Geometry.displayIndex(for: current, in: displays) else { return false }
        let display = displays[index]
        let resizable = isSettable(window, kAXSizeAttribute)

        let target: CGRect, bounds: CGRect
        switch action {
        case .previousDisplay, .nextDisplay:
            guard displays.count > 1 else { return false }
            var step = 1
            if case .previousDisplay = action { step = -1 }
            bounds = displays[(index + step + displays.count) % displays.count]
            target = Geometry.transfer(current, from: display, to: bounds, resizable: resizable)
        case .fill(let unit):
            bounds = display
            let zone = Geometry.fraction(unit, of: display)
            target = resizable ? zone : Geometry.center(current.size, in: zone)
        case .center:
            bounds = display
            target = Geometry.center(current.size, in: display)
        case .snapBack:
            guard let entry = history.first(where: { CFEqual($0.window, window) }) else { return false }
            target = entry.original
            bounds = Geometry.displayIndex(for: target, in: displays).map { displays[$0] } ?? display
        }

        let result = withoutAnimation(app) { move(window, to: target, within: bounds, resizable: resizable) }
        guard let result else { return false }
        remember(window, action: action, before: current, after: result)
        return true
    }

    /// Fills `unit` of `display` with the window of `pid` that is at `frame`. `before` is where Snap Back returns it to.
    func snap(pid: pid_t, frame: CGRect, to unit: CGRect, of display: CGRect, before: CGRect) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let windows = [element(app, kAXFocusedWindowAttribute)].compactMap { $0 }
            + (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? [])
        guard let window = windows.first(where: { self.frame(of: $0).map { Self.near($0, frame) } ?? false }),
              bool(window, "AXFullScreen") != true else { return false }
        let resizable = isSettable(window, kAXSizeAttribute)
        let zone = Geometry.fraction(unit, of: display)
        let target = resizable ? zone : Geometry.center(frame.size, in: zone)
        guard let result = withoutAnimation(app, { move(window, to: target, within: display, resizable: resizable) }) else { return false }
        remember(window, action: .fill(unit), before: before, after: result)
        return true
    }

    /// Puts a window back at `target` after displays changed. Leaves Snap Back's memory alone.
    func restore(_ info: WindowInfo, to target: CGRect, within bounds: CGRect) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let app = AXUIElementCreateApplication(info.pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let window = (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).first {
            var id: CGWindowID = 0
            return _AXUIElementGetWindow($0, &id) == .success && id == info.id
        }
        guard let window, bool(window, "AXFullScreen") != true else { return false }
        let resizable = isSettable(window, kAXSizeAttribute)
        return withoutAnimation(app) { move(window, to: target, within: bounds, resizable: resizable) } != nil
    }

    /// Usable area of every display (menu bar and Dock excluded), left to right.
    static func displays() -> [CGRect] {
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map(\.visibleFrame)
            .map { CGRect(x: $0.minX, y: primary.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
            .sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }
    }

    // MARK: - Moving

    private func move(_ window: AXUIElement, to target: CGRect, within bounds: CGRect, resizable: Bool) -> CGRect? {
        // macOS limits a window's size by the display it is on, so size it again after it arrives.
        if resizable { set(window, size: target.size) }
        guard set(window, origin: target.origin) else { return nil }
        if resizable { set(window, size: target.size) }

        guard var actual = frame(of: window) else { return target }
        // Apps with a minimum size can end up larger than asked: pull them back on screen.
        let fitted = Geometry.shift(CGRect(origin: target.origin, size: actual.size), into: bounds)
        if abs(fitted.minX - actual.minX) > 1 || abs(fitted.minY - actual.minY) > 1 {
            set(window, origin: fitted.origin)
            actual = frame(of: window) ?? fitted
        }
        return actual
    }

    /// Some apps animate programmatic moves while this flag is on, which breaks back-to-back changes.
    private func withoutAnimation<T>(_ app: AXUIElement, _ body: () -> T) -> T {
        let key = "AXEnhancedUserInterface"
        guard bool(app, key) == true else { return body() }
        AXUIElementSetAttributeValue(app, key as CFString, kCFBooleanFalse)
        defer { AXUIElementSetAttributeValue(app, key as CFString, kCFBooleanTrue) }
        return body()
    }

    /// Keeps the frame from before the first shortcut, until the user moves the window by hand.
    private func remember(_ window: AXUIElement, action: Action, before: CGRect, after: CGRect) {
        let old = history.firstIndex { CFEqual($0.window, window) }.map { history.remove(at: $0) }
        if case .snapBack = action { return }
        let untouched = old.map { Self.near($0.last, before) } ?? false
        history.append(History(window: window, original: untouched ? old!.original : before, last: after))
        if history.count > 100 { history.removeFirst() }
    }

    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
    }

    // MARK: - Accessibility attributes

    private func value(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
        var out: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, key as CFString, &out) == .success ? out : nil
    }

    private func element(_ e: AXUIElement, _ key: String) -> AXUIElement? {
        guard let v = value(e, key), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private func bool(_ e: AXUIElement, _ key: String) -> Bool? { value(e, key) as? Bool }

    private func isSettable(_ e: AXUIElement, _ key: String) -> Bool {
        var out: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(e, key as CFString, &out) == .success && out.boolValue
    }

    func frame(of window: AXUIElement) -> CGRect? {
        guard let p = value(window, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(window, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    @discardableResult
    private func set(_ window: AXUIElement, origin: CGPoint) -> Bool {
        var origin = origin
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString,
                                            AXValueCreate(.cgPoint, &origin)!) == .success
    }

    @discardableResult
    private func set(_ window: AXUIElement, size: CGSize) -> Bool {
        var size = size
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString,
                                            AXValueCreate(.cgSize, &size)!) == .success
    }
}
