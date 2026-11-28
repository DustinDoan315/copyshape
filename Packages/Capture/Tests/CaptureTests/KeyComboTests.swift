import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
@testable import Capture

struct KeyComboTests {
    @Test func defaultsDisplayLikeTheMenu() {
        #expect(KeyCombo.captureZone.displayString == "⌥⇧C")
        #expect(KeyCombo.captureSameZone.displayString == "⌥⇧R")
    }

    @Test func recordsCommandShiftTwo() throws {
        let combo = try #require(KeyCombo(keyCode: UInt16(kVK_ANSI_2), modifierFlags: [.command, .shift]))
        #expect(combo.displayString == "⇧⌘2")
        #expect(combo.menuCharacter == "2")
        #expect(combo.usesCommand && combo.usesShift && !combo.usesOption)
    }

    @Test func modifierOrderIsControlOptionShiftCommand() throws {
        let combo = try #require(KeyCombo(keyCode: UInt16(kVK_F5), modifierFlags: [.command, .shift, .option, .control]))
        #expect(combo.displayString == "⌃⌥⇧⌘F5")
        #expect(combo.menuCharacter == nil)
    }

    @Test func rejectsUnsafeShortcuts() {
        // Shift alone would steal a capital letter from every text field.
        #expect(KeyCombo(keyCode: UInt16(kVK_ANSI_C), modifierFlags: [.shift]) == nil)
        #expect(KeyCombo(keyCode: UInt16(kVK_ANSI_C), modifierFlags: []) == nil)
        // A key with no name (e.g. a bare modifier key code) is not a shortcut.
        #expect(KeyCombo(keyCode: UInt16(kVK_Shift), modifierFlags: [.command]) == nil)
    }

    @Test func survivesSaving() throws {
        let data = try JSONEncoder().encode(KeyCombo.captureZone)
        #expect(try JSONDecoder().decode(KeyCombo.self, from: data) == .captureZone)
    }
}
