import Carbon.HIToolbox

final class HotKeys {
    private let onPress: (Int) -> Void
    private var refs: [EventHotKeyRef] = []

    init(onPress: @escaping (Int) -> Void) {
        self.onPress = onPress
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Unmanaged<HotKeys>.fromOpaque(context!).takeUnretainedValue().onPress(Int(id.id))
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces all registrations. Returns the indices that macOS refused.
    func register(_ combos: [KeyCombo?]) -> Set<Int> {
        unregisterAll()
        var failed: Set<Int> = []
        for (index, combo) in combos.enumerated() {
            guard let combo else { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x57484F50), id: UInt32(index)) // 'WHOP'
            let status = RegisterEventHotKey(UInt32(combo.key), UInt32(combo.modifiers), id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.insert(index) }
        }
        return failed
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
    }
}
