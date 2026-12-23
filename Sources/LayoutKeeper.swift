import AppKit
import OSLog

struct WindowInfo: Equatable { let id: CGWindowID, pid: pid_t, app: String, frame: CGRect }

/// A connected display. The UUID stays the same when a display reconnects; its display ID does not.
struct DisplayInfo: Equatable { let uuid: String, full: CGRect, usable: CGRect }

/// Remembers which display each window is on and puts windows back after displays sleep or drop out and return.
/// Displays can disconnect several times in the first seconds after waking, so it waits for them to settle.
final class LayoutKeeper {
    struct Spot: Equatable { let window: WindowInfo, display: String, offset: CGPoint }

    /// Seconds after the last display change to check for moved windows. Some apps move their windows again late.
    static let checks = [3.0, 6.0, 10.0]
    private static let log = Logger(subsystem: "local.windowhop", category: "layout")

    // Replaced by tests.
    var displays: () -> [DisplayInfo] = LayoutKeeper.currentDisplays
    var windows: () -> [WindowInfo] = LayoutKeeper.currentWindows
    var restore: (WindowInfo, CGRect, CGRect) -> Bool
    var schedule: (Double, @escaping () -> Void) -> Void = { delay, body in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: body)
    }

    /// The last settled layout for each set of displays.
    private var layouts: [[String]: [Spot]] = [:]
    private var key: [String] = []
    private var asleep = false
    /// True from the first sign of a display change until the windows are back. Nothing is remembered meanwhile.
    private(set) var settling = false
    private var generation = 0
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    init(mover: WindowMover) {
        restore = { mover.restore($0, to: $1, within: $2) }
    }

    var isEnabled: Bool {
        get { timer != nil }
        set {
            guard newValue != isEnabled else { return }
            if newValue { start() } else { stop() }
        }
    }

    private func start() {
        begin()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let workspace = NSWorkspace.shared.notificationCenter
        // Only the displays' own sleep and wake: the Mac can wake in the background with its displays still off.
        observers.append(workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.displaysSlept() })
        observers.append(workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.displaysWoke() })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                                                queue: .main) { [weak self] _ in self?.displaysChanged() })
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        for o in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(o)
            NotificationCenter.default.removeObserver(o)
        }
        observers = []
        layouts = [:]
        generation += 1
        settling = false
        asleep = false
    }

    // MARK: - Events

    /// Starts from the current layout.
    func begin() {
        key = Self.key(displays())
        remember()
    }

    func tick() {
        guard !asleep, !settling else { return }
        // The display list can change before the notification arrives.
        if Self.key(displays()) != key { return displaysChanged() }
        remember()
    }

    func displaysSlept() {
        asleep = true
        settling = true
        generation += 1
    }

    func displaysWoke() {
        asleep = false
        displaysChanged()
    }

    func displaysChanged() {
        settling = true
        generation += 1
        guard !asleep else { return }
        let current = generation
        for (i, delay) in Self.checks.enumerated() {
            schedule(delay) { [weak self] in
                guard let self, self.generation == current else { return }
                self.putBack()
                if i == Self.checks.count - 1 {
                    self.settling = false
                    self.remember()
                }
            }
        }
    }

    // MARK: - Remembering and restoring

    private func remember() {
        let now = displays()
        // With one display there is nowhere else for a window to go.
        guard now.count > 1 else { return }
        layouts[key] = Self.spots(windows(), on: now)
    }

    private func putBack() {
        let now = displays()
        key = Self.key(now)
        guard now.count > 1, let saved = layouts[key] else { return }
        for (window, target, bounds) in Self.moves(from: saved, windows: windows(), displays: now) {
            let ok = restore(window, target, bounds)
            Self.log.notice("\(ok ? "Put back" : "Could not move", privacy: .public) \(window.app, privacy: .public) window \(window.id)")
        }
    }

    static func key(_ displays: [DisplayInfo]) -> [String] { displays.map(\.uuid).sorted() }

    static func spots(_ windows: [WindowInfo], on displays: [DisplayInfo]) -> [Spot] {
        windows.compactMap { w in
            guard let i = Geometry.displayIndex(for: w.frame, in: displays.map(\.full)) else { return nil }
            let d = displays[i]
            return Spot(window: w, display: d.uuid, offset: CGPoint(x: w.frame.minX - d.full.minX, y: w.frame.minY - d.full.minY))
        }
    }

    /// Only windows now on a different display than before. Moves within a display are left alone.
    static func moves(from saved: [Spot], windows: [WindowInfo], displays: [DisplayInfo]) -> [(WindowInfo, CGRect, CGRect)] {
        windows.compactMap { w in
            guard let spot = saved.first(where: { $0.window.id == w.id && $0.window.pid == w.pid }),
                  let home = displays.first(where: { $0.uuid == spot.display }),
                  let i = Geometry.displayIndex(for: w.frame, in: displays.map(\.full)), displays[i].uuid != home.uuid else { return nil }
            let target = CGRect(origin: CGPoint(x: home.full.minX + spot.offset.x, y: home.full.minY + spot.offset.y), size: spot.window.frame.size)
            return (w, target, home.usable)
        }
    }

    // MARK: - System state

    private static func currentDisplays() -> [DisplayInfo] {
        guard let primary = NSScreen.screens.first else { return [] }
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: primary.frame.maxY - r.maxY, width: r.width, height: r.height) }
        return NSScreen.screens.compactMap { s in
            guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                  let name = CFUUIDCreateString(nil, uuid) as String? else { return nil }
            return DisplayInfo(uuid: name, full: flip(s.frame), usable: flip(s.visibleFrame))
        }
    }

    /// Ordinary windows on the Spaces currently showing.
    private static func currentWindows() -> [WindowInfo] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dict) else { return nil }
            return WindowInfo(id: id, pid: pid, app: info[kCGWindowOwnerName as String] as? String ?? "?", frame: frame)
        }
    }
}
