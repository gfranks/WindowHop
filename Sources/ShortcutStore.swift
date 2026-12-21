import AppKit
import Carbon.HIToolbox

/// The current hotkey for each entry in `shortcuts`, saved to UserDefaults when it differs from the default.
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

    var onChange: (() -> Void)?
    private let defaults: UserDefaults
    private static let defaultsKey = "shortcuts"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.dictionary(forKey: Self.defaultsKey) as? [String: [Int]] ?? [:]
        combos = shortcuts.map { s in
            guard let v = saved[s.title] else { return s.defaultCombo }
            return v.count == 2 ? KeyCombo(key: v[0], modifiers: v[1]) : nil
        }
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
