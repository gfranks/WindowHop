import AppKit
import Carbon.HIToolbox

struct KeyCombo: Equatable {
    let key: Int
    /// Carbon modifier flags.
    let modifiers: Int

    init(key: Int, modifiers: Int) {
        self.key = key
        self.modifiers = modifiers
    }

    init(event: NSEvent) {
        var m = 0
        if event.modifierFlags.contains(.control) { m |= controlKey }
        if event.modifierFlags.contains(.option) { m |= optionKey }
        if event.modifierFlags.contains(.shift) { m |= shiftKey }
        if event.modifierFlags.contains(.command) { m |= cmdKey }
        self.init(key: Int(event.keyCode), modifiers: m)
    }

    /// Without one of these the hotkey would swallow ordinary typing.
    var isUsable: Bool {
        modifiers & (controlKey | optionKey | cmdKey) != 0 || Self.functionKeys.contains(key)
    }

    var display: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & $0.0 != 0 }.map(\.1).joined() + keyName
    }

    var cocoaModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & controlKey != 0 { flags.insert(.control) }
        if modifiers & optionKey != 0 { flags.insert(.option) }
        if modifiers & shiftKey != 0 { flags.insert(.shift) }
        if modifiers & cmdKey != 0 { flags.insert(.command) }
        return flags
    }

    var menuKey: String {
        if let n = Self.functionKeys.firstIndex(of: key) { return Self.scalar(NSF1FunctionKey + n) }
        return Self.special[key]?.menu ?? character.lowercased()
    }

    /// True when an enabled macOS shortcut (Mission Control, Spotlight…) uses the same keys.
    var usedByMacOS: Bool {
        var out: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&out) == noErr, let list = out?.takeRetainedValue() as? [[String: Any]] else { return false }
        return list.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && $0[kHISymbolicHotKeyCode as String] as? Int == key
                && ($0[kHISymbolicHotKeyModifiers as String] as? Int).map { $0 & 0x1F00 } == modifiers
        }
    }

    private var keyName: String {
        if let n = Self.functionKeys.firstIndex(of: key) { return "F\(n + 1)" }
        if let special = Self.special[key] { return special.name }
        let c = character.uppercased()
        return c.isEmpty ? "Key \(key)" : c
    }

    /// What the key types on the current keyboard layout.
    private var character: String {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(key), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
        }
        guard status == noErr else { return "" }
        return String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .controlCharacters)
    }

    private static func scalar(_ v: Int) -> String { String(UnicodeScalar(UInt32(v))!) }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let special: [Int: (name: String, menu: String)] = [
        kVK_LeftArrow: ("←", scalar(NSLeftArrowFunctionKey)),
        kVK_RightArrow: ("→", scalar(NSRightArrowFunctionKey)),
        kVK_UpArrow: ("↑", scalar(NSUpArrowFunctionKey)),
        kVK_DownArrow: ("↓", scalar(NSDownArrowFunctionKey)),
        kVK_Home: ("Home", scalar(NSHomeFunctionKey)),
        kVK_End: ("End", scalar(NSEndFunctionKey)),
        kVK_PageUp: ("Page Up", scalar(NSPageUpFunctionKey)),
        kVK_PageDown: ("Page Down", scalar(NSPageDownFunctionKey)),
        kVK_Space: ("Space", " "),
        kVK_Return: ("↩", "\r"),
        kVK_Tab: ("⇥", "\t"),
        kVK_Escape: ("Esc", "\u{1B}"),
        kVK_Delete: ("⌫", "\u{8}"),
        kVK_ForwardDelete: ("⌦", scalar(NSDeleteFunctionKey)),
        kVK_ANSI_KeypadEnter: ("Enter", "\u{3}"),
    ]
}
