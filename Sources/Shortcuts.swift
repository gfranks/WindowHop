import Carbon.HIToolbox
import CoreGraphics

enum Action {
    case previousDisplay, nextDisplay
    case fill(CGRect)
    case center, snapBack
}

struct Shortcut {
    /// Also the key its hotkey is saved under.
    let title: String
    let action: Action
    let defaultCombo: KeyCombo
    var separatorAfter = false

    init(title: String, action: Action, key: Int, modifiers: Int, separatorAfter: Bool = false) {
        self.title = title
        self.action = action
        self.defaultCombo = KeyCombo(key: key, modifiers: modifiers)
        self.separatorAfter = separatorAfter
    }
}

private let ctrlOpt = controlKey | optionKey
private let ctrlOptCmd = controlKey | optionKey | cmdKey
private let ctrlOptShift = controlKey | optionKey | shiftKey

private func unit(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Action {
    .fill(CGRect(x: x, y: y, width: w, height: h))
}

/// Every action, with SizeUp 1.7.4's default shortcut. Users change them in Settings.
let shortcuts: [Shortcut] = [
    .init(title: "Previous Display", action: .previousDisplay, key: kVK_LeftArrow, modifiers: ctrlOpt),
    .init(title: "Next Display", action: .nextDisplay, key: kVK_RightArrow, modifiers: ctrlOpt, separatorAfter: true),

    .init(title: "Left Half", action: unit(0, 0, 0.5, 1), key: kVK_LeftArrow, modifiers: ctrlOptCmd),
    .init(title: "Right Half", action: unit(0.5, 0, 0.5, 1), key: kVK_RightArrow, modifiers: ctrlOptCmd),
    .init(title: "Top Half", action: unit(0, 0, 1, 0.5), key: kVK_UpArrow, modifiers: ctrlOptCmd),
    .init(title: "Bottom Half", action: unit(0, 0.5, 1, 0.5), key: kVK_DownArrow, modifiers: ctrlOptCmd, separatorAfter: true),

    .init(title: "Upper Left", action: unit(0, 0, 0.5, 0.5), key: kVK_LeftArrow, modifiers: ctrlOptShift),
    .init(title: "Upper Right", action: unit(0.5, 0, 0.5, 0.5), key: kVK_UpArrow, modifiers: ctrlOptShift),
    .init(title: "Lower Left", action: unit(0, 0.5, 0.5, 0.5), key: kVK_DownArrow, modifiers: ctrlOptShift),
    .init(title: "Lower Right", action: unit(0.5, 0.5, 0.5, 0.5), key: kVK_RightArrow, modifiers: ctrlOptShift, separatorAfter: true),

    .init(title: "Fill Screen", action: unit(0, 0, 1, 1), key: kVK_ANSI_M, modifiers: ctrlOptCmd),
    .init(title: "Center", action: .center, key: kVK_ANSI_C, modifiers: ctrlOptCmd),
    .init(title: "Snap Back", action: .snapBack, key: kVK_ANSI_Slash, modifiers: ctrlOptCmd),
]
