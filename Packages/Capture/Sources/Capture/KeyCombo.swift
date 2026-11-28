import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut, in Carbon key code + modifier terms (what `RegisterEventHotKey` takes).
public struct KeyCombo: Hashable, Sendable, Codable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// ⌥⇧C — capture a new zone.
    public static let captureZone = KeyCombo(keyCode: UInt32(kVK_ANSI_C), modifiers: UInt32(optionKey | shiftKey))
    /// ⌥⇧R — capture the same zone again.
    public static let captureSameZone = KeyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(optionKey | shiftKey))

    /// Builds a shortcut from a recorded key press. Nil when it can't be a safe global
    /// shortcut: it needs ⌘, ⌥ or ⌃ (Shift alone would hijack typing), and a non-modifier key.
    public init?(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) {
        let flags = modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.intersection([.command, .option, .control]).isEmpty,
              KeyNames.name(for: UInt32(keyCode)) != nil else { return nil }
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        self.init(keyCode: UInt32(keyCode), modifiers: carbon)
    }

    /// "⌥⇧C", in Apple's modifier order (⌃⌥⇧⌘).
    public var displayString: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + (KeyNames.name(for: keyCode) ?? "?")
    }

    /// The key as a lowercase character for menu key equivalents, when it is a letter or digit.
    public var menuCharacter: Character? {
        guard let name = KeyNames.name(for: keyCode), name.count == 1, let c = name.lowercased().first,
              c.isLetter || c.isNumber else { return nil }
        return c
    }

    public var usesCommand: Bool { modifiers & UInt32(cmdKey) != 0 }
    public var usesOption: Bool { modifiers & UInt32(optionKey) != 0 }
    public var usesControl: Bool { modifiers & UInt32(controlKey) != 0 }
    public var usesShift: Bool { modifiers & UInt32(shiftKey) != 0 }
}

/// Names for keys on an ANSI layout (labels as printed on the keycaps).
enum KeyNames {
    private static let names: [Int: String] = {
        var map: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E", kVK_ANSI_F: "F",
            kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
            kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R",
            kVK_ANSI_S: "S", kVK_ANSI_T: "T", kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
            kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
            kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
            kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        ]
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for (index, code) in functionKeys.enumerated() { map[code] = "F\(index + 1)" }
        return map
    }()

    static func name(for keyCode: UInt32) -> String? { names[Int(keyCode)] }
}
