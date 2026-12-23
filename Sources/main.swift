import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = WindowMover()
    private lazy var dragSnapper = DragSnapper(mover: mover)
    private lazy var layoutKeeper = LayoutKeeper(mover: mover)
    private var hotKeys: HotKeys!
    private var statusItem: NSStatusItem!
    private let store = ShortcutStore()
    private lazy var settings = SettingsWindow(store: store)
    private let permissionItem = NSMenuItem(title: "Grant Accessibility Access…", action: #selector(openPermission), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")

    func applicationDidFinishLaunching(_: Notification) {
        hotKeys = HotKeys { [weak self] in self?.run($0) }
        store.onChange = { [weak self] in self?.applySettings() }
        buildMenu()
        applySettings()
        promptForAccess()
    }

    private func run(_ index: Int) {
        guard AXIsProcessTrusted() else { return promptForAccess() }
        if !mover.perform(shortcuts[index].action) { NSSound.beep() }
    }

    private func applySettings() {
        dragSnapper.isEnabled = store.dragSnap
        layoutKeeper.isEnabled = store.keepLayout
        if store.recording != nil {
            hotKeys.unregisterAll()
        } else {
            store.failed = hotKeys.register(store.combos)
        }
        for item in statusItem.menu!.items where item.action == #selector(menuAction) {
            let combo = store.combos[item.tag]
            item.keyEquivalent = combo?.menuKey ?? ""
            item.keyEquivalentModifierMask = combo?.cocoaModifiers ?? []
        }
    }

    private func promptForAccess() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = menuBarIcon()
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(permissionItem)
        for (index, s) in shortcuts.enumerated() {
            let item = NSMenuItem(title: s.title, action: #selector(menuAction), keyEquivalent: "")
            item.tag = index
            menu.addItem(item)
            if s.separatorAfter { menu.addItem(.separator()) }
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ""))
        menu.addItem(loginItem)
        menu.addItem(NSMenuItem(title: "Quit WindowHop", action: #selector(NSApplication.terminate), keyEquivalent: ""))
        for item in menu.items where item.action != #selector(NSApplication.terminate) { item.target = self }
        statusItem.menu = menu
    }

    func menuWillOpen(_: NSMenu) {
        permissionItem.isHidden = AXIsProcessTrusted()
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func menuAction(_ sender: NSMenuItem) { run(sender.tag) }

    @objc private func openSettings() { settings.show() }

    @objc private func openPermission() {
        promptForAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// Opening the app again while it runs shows Settings.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        settings.show()
        return false
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
