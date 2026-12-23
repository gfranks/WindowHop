import AppKit
import Carbon.HIToolbox

/// The user's settings: the hotkey for each entry in `shortcuts` (saved when it differs from the default) and two switches.
final class ShortcutStore: ObservableObject {
    @Published private(set) var combos: [KeyCombo?]
    @Published private(set) var message: String?
    @Published var failed: Set<Int> = []
    /// Index of the row waiting for a key press. Hotkeys are off meanwhile so any combo can be typed.
    @Published var recording: Int? {
        didSet {
            guard recording != oldValue else { return }
            if recording != nil { message = nil }
            onChange?()
        }
    }

    /// Off until the user asks for it, because macOS has its own edge tiling.
    @Published var dragSnap: Bool {
        didSet {
            defaults.set(dragSnap, forKey: Self.dragKey)
            onChange?()
        }
    }

    @Published var keepLayout: Bool {
        didSet {
            defaults.set(keepLayout, forKey: Self.layoutKey)
            onChange?()
        }
    }

    var onChange: (() -> Void)?
    private let defaults: UserDefaults
    private static let defaultsKey = "shortcuts"
    private static let dragKey = "dragSnap"
    private static let layoutKey = "keepLayout"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        dragSnap = defaults.bool(forKey: Self.dragKey)
        keepLayout = defaults.bool(forKey: Self.layoutKey)
        let saved = defaults.dictionary(forKey: Self.defaultsKey) as? [String: [Int]] ?? [:]
        combos = shortcuts.map { s in
            guard let v = saved[s.title] else { return s.defaultCombo }
            return v.count == 2 ? KeyCombo(key: v[0], modifiers: v[1]) : nil
        }
    }

    /// True when macOS also tiles windows dragged to an edge. Its switches are on unless turned off.
    static var macOSTilesOnDrag: Bool {
        let domain = UserDefaults(suiteName: "com.apple.WindowManager")
        return ["EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag"].contains { domain?.object(forKey: $0) as? Bool ?? true }
    }

    func record(_ event: NSEvent) {
        guard let index = recording else { return }
        let combo = KeyCombo(event: event)
        if combo.modifiers == 0, combo.key == kVK_Escape { recording = nil; return }
        if combo.modifiers == 0, combo.key == kVK_Delete || combo.key == kVK_ForwardDelete { assign(nil, to: index); return }
        guard combo.isUsable else {
            message = "Include ⌃, ⌥ or ⌘ in the shortcut."
            return
        }
        assign(combo, to: index)
    }

    func assign(_ combo: KeyCombo?, to index: Int) {
        var note: String?
        if let combo {
            if let other = combos.indices.first(where: { $0 != index && combos[$0] == combo }) {
                combos[other] = nil
                note = "\(combo.display) was used by \(shortcuts[other].title), which now has no shortcut."
            } else if combo.usedByMacOS {
                note = "\(combo.display) is also a macOS shortcut, so it may not reach WindowHop."
            }
        }
        combos[index] = combo
        commit(note)
    }

    func restoreDefaults() {
        combos = shortcuts.map(\.defaultCombo)
        commit(nil)
    }

    private func commit(_ note: String?) {
        var saved: [String: [Int]] = [:]
        for (s, combo) in zip(shortcuts, combos) where combo != s.defaultCombo {
            saved[s.title] = combo.map { [$0.key, $0.modifiers] } ?? []
        }
        defaults.set(saved, forKey: Self.defaultsKey)
        message = note
        if recording != nil { recording = nil } else { onChange?() }
    }
}
