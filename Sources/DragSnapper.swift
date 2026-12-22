import AppKit

/// Snaps a window when it is dragged to a screen edge or corner and dropped there.
/// Finds windows through the window list, so other apps are only messaged when a window is dropped in a zone.
final class DragSnapper {
    struct Drop: Equatable { let unit: CGRect, display: CGRect }
    private struct Drag { let id: CGWindowID; let pid: pid_t; let start: CGRect; var last: CGRect; var moving = false }

    private let mover: WindowMover
    private var monitor: Any?
    private var drag: Drag?
    private var pressed = false
    private var lastSample = 0.0
    private(set) var drop: Drop?
    /// Replaced by tests, which can check drag detection without Accessibility access.
    var isTrusted = { AXIsProcessTrusted() }
    private lazy var preview = PreviewPanel()

    init(mover: WindowMover) { self.mover = mover }

    var isEnabled: Bool {
        get { monitor != nil }
        set {
            guard newValue != isEnabled else { return }
            if newValue {
                monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                    let point = Self.flip(NSEvent.mouseLocation)
                    switch event.type {
                    case .leftMouseDown: self?.mouseDown()
                    case .leftMouseDragged: self?.mouseDragged(to: point, time: event.timestamp)
                    default: self?.mouseUp()
                    }
                }
            } else {
                NSEvent.removeMonitor(monitor!)
                monitor = nil
                reset()
            }
        }
    }

    func mouseDown() {
        reset()
        pressed = true
    }

    func mouseDragged(to point: CGPoint, time: TimeInterval) {
        if pressed {
            pressed = false
            guard isTrusted(), let w = Self.window(at: point) else { return }
            drag = Drag(id: w.id, pid: w.pid, start: w.frame, last: w.frame)
            lastSample = time
            return
        }
        guard var d = drag else { return }
        if !d.moving {
            // Dragging can also mean selecting text or resizing: wait until the window moves at a constant size.
            guard time - lastSample > 0.05, let now = Self.frame(of: d.id) else { return }
            lastSample = time
            d.moving = now.size == d.last.size && now.origin != d.last.origin
            d.last = now
            drag = d
        }
        show(d.moving ? Self.drop(at: point) : nil)
    }

    func mouseUp() {
        defer { reset() }
        guard let drag, let drop else { return }
        // Let the app finish its own handling of the drag first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [mover] in
            guard let frame = Self.frame(of: drag.id) else { return }
            if !mover.snap(pid: drag.pid, frame: frame, to: drop.unit, of: drop.display, before: drag.start) { NSSound.beep() }
        }
    }

    private func reset() {
        pressed = false
        drag = nil
        show(nil)
    }

    private func show(_ new: Drop?) {
        guard new != drop else { return }
        drop = new
        if let new { preview.show(Self.flip(Geometry.fraction(new.unit, of: new.display))) } else { preview.orderOut(nil) }
    }

    private static func drop(at point: CGPoint) -> Drop? {
        let screens = NSScreen.screens.map { (full: flip($0.frame), usable: flip($0.visibleFrame)) }
        // The pointer can sit exactly on the far edge, which `contains` leaves out.
        guard let screen = screens.first(where: { $0.full.contains(point) })
            ?? screens.first(where: { $0.full.insetBy(dx: -1, dy: -1).contains(point) }),
            let unit = Geometry.dragZone(at: point, in: screen.full) else { return nil }
        return Drop(unit: unit, display: screen.usable)
    }

    // MARK: - Coordinates and window list

    private static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    private static func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight - p.y) }
    private static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    private static func window(at point: CGPoint) -> (id: CGWindowID, pid: pid_t, frame: CGRect)? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        // Front to back. Layer 0 is where ordinary windows live.
        for info in list where info[kCGWindowLayer as String] as? Int == 0 {
            // The window may trail the pointer slightly when a drag starts at its edge.
            guard let frame = bounds(info), frame.insetBy(dx: -4, dy: -4).contains(point),
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { continue }
            return (id, pid, frame)
        }
        return nil
    }

    private static func frame(of id: CGWindowID) -> CGRect? {
        (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first.flatMap(bounds)
    }

    private static func bounds(_ info: [String: Any]) -> CGRect? {
        (info[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}

/// Shows where the window will land.
private final class PreviewPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .floating
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = 10
        box.borderWidth = 2
        box.borderColor = .controlAccentColor
        box.fillColor = .controlAccentColor.withAlphaComponent(0.25)
        contentView = box
    }

    func show(_ frame: NSRect) {
        setFrame(frame.insetBy(dx: 4, dy: 4), display: true)
        orderFrontRegardless()
    }
}
