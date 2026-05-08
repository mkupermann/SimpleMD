// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import AppKit

/// NSTextView subclass that provides a context menu with every app action:
/// standard Edit (Cut/Copy/Paste/...), Format (all 19), Find / Replace, File, Render Clipboard.
final class EditorTextView: NSTextView {

    override func menu(for event: NSEvent) -> NSMenu? {
        // Start from the system-built default (Cut/Copy/Paste/Look Up/Spelling/...).
        let menu = super.menu(for: event) ?? NSMenu()
        menu.addItem(.separator())
        menu.addItem(buildFormatMenuItem())
        menu.addItem(buildFindMenuItem())
        menu.addItem(buildFileMenuItem())
        menu.addItem(.separator())
        let clip = NSMenuItem(title: "Render Clipboard",
                              action: #selector(AppDelegate.menuRenderClipboard),
                              keyEquivalent: "")
        clip.target = AppDelegate.shared
        menu.addItem(clip)
        return menu
    }

    private func buildFormatMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Format", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Format")
        root.submenu = sub
        for fmt in Format.allCases {
            let (key, mods) = fmt.keyEquivalent
            let mi = NSMenuItem(title: fmt.displayName,
                                action: #selector(AppDelegate.menuApplyFormat(_:)),
                                keyEquivalent: key)
            mi.keyEquivalentModifierMask = mods
            mi.representedObject = fmt.rawValue
            mi.target = AppDelegate.shared
            sub.addItem(mi)
            if fmt.trailingSeparator { sub.addItem(.separator()) }
        }
        return root
    }

    private func buildFindMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Find", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Find")
        root.submenu = sub
        let entries: [(String, String, NSEvent.ModifierFlags, NSTextFinder.Action)] = [
            ("Find…",                "f", .command,                    .showFindInterface),
            ("Find and Replace…",    "f", [.command, .option],         .showReplaceInterface),
            ("Find Next",            "g", .command,                    .nextMatch),
            ("Find Previous",        "G", [.command, .shift],          .previousMatch),
            ("Use Selection for Find","e",.command,                    .setSearchString),
        ]
        for (title, key, mods, action) in entries {
            let mi = NSMenuItem(title: title,
                                action: #selector(NSResponder.performTextFinderAction(_:)),
                                keyEquivalent: key)
            mi.keyEquivalentModifierMask = mods
            mi.tag = action.rawValue
            sub.addItem(mi)
        }
        return root
    }

    private func buildFileMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "File")
        root.submenu = sub
        let entries: [(String, Selector, String, NSEvent.ModifierFlags)] = [
            ("New",                       #selector(AppDelegate.menuNew),         "n", .command),
            ("Open…",                     #selector(AppDelegate.menuOpen),        "o", .command),
            ("Save",                      #selector(AppDelegate.menuSave),        "s", .command),
            ("Save As…",                  #selector(AppDelegate.menuSaveAs),      "S", [.command, .shift]),
            ("Export to Word (.docx)…",   #selector(AppDelegate.menuExportDocx),  "e", [.command, .shift]),
        ]
        for (title, sel, key, mods) in entries {
            let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            mi.keyEquivalentModifierMask = mods
            mi.target = AppDelegate.shared
            sub.addItem(mi)
        }
        return root
    }
}
