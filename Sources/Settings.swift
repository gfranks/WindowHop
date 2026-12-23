import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: ShortcutStore
    @State private var macOSTiles = ShortcutStore.macOSTilesOnDrag

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(shortcuts.indices, id: \.self) { index in
                row(index)
                if shortcuts[index].separatorAfter { Divider().padding(.vertical, 4) }
            }
            Divider().padding(.vertical, 4)
            dragging
            Divider().padding(.vertical, 4)
            Toggle("Put windows back when displays wake or reconnect", isOn: $store.keepLayout)
            Text("Returns windows that macOS moved to another display. Takes a few seconds.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            HStack(alignment: .top) {
                Text(store.message ?? "Click a shortcut, then press the new keys. Delete clears it, Esc cancels.")
                    .font(.callout)
                    .foregroundStyle(store.message == nil ? .secondary : .primary)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                Button("Restore Defaults") { store.restoreDefaults() }
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private var dragging: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Snap windows dragged to a screen edge", isOn: $store.dragSnap)
            Text("Sides and bottom give halves, corners give quarters, the top fills the screen.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if store.dragSnap, macOSTiles {
                HStack(alignment: .top) {
                    Text("macOS is tiling dragged windows too. Turn off its “Drag windows to…” tiling options in Desktop & Dock.")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Open…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!)
                    }
                    .accessibilityLabel("Open Desktop & Dock settings")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            macOSTiles = ShortcutStore.macOSTilesOnDrag
        }
    }

    private func row(_ index: Int) -> some View {
        let recording = store.recording == index
        let failed = store.failed.contains(index)
        return HStack {
            Text(shortcuts[index].title)
            Spacer()
            if failed {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help("macOS refused this shortcut. Try another one.")
            }
            Button { store.recording = recording ? nil : index } label: {
                Text(recording ? "Press keys…" : store.combos[index]?.display ?? "None")
                    .foregroundStyle(recording ? Color.accentColor : store.combos[index] == nil ? .secondary : .primary)
                    .frame(width: 120)
            }
            .accessibilityLabel("Shortcut for \(shortcuts[index].title)")
            .accessibilityValue(store.combos[index]?.display ?? "None")
            Button { store.assign(nil, to: index) } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(store.combos[index] == nil)
                .help("Clear")
                .accessibilityLabel("Clear shortcut for \(shortcuts[index].title)")
        }
    }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    private let store: ShortcutStore
    private let window: NSWindow
    private var monitor: Any?

    init(store: ShortcutStore) {
        self.store = store
        let host = NSHostingController(rootView: SettingsView(store: store))
        host.sizingOptions = .preferredContentSize
        window = NSWindow(contentViewController: host)
        super.init()
        window.title = "WindowHop Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window.isKeyWindow else { return event }
            if self.store.recording != nil {
                self.store.record(event)
                return nil
            }
            // No main menu in a menu bar app, so ⌘W needs handling here.
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
                self.window.performClose(nil)
                return nil
            }
            return event
        }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_: Notification) { store.recording = nil }
}
