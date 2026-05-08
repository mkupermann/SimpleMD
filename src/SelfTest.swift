// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import AppKit
import Foundation

enum SelfTest {

    static func render(input: String, outPath: String) -> Int32 {
        let html = Markdown.styledHTML(body: Markdown.toHTML(input))
        return write(html, to: outPath)
    }

    static func renderClipboard(outPath: String) -> Int32 {
        let pb = NSPasteboard.general
        let s = pb.string(forType: .string) ?? ""
        return render(input: s, outPath: outPath)
    }

    static func applyFormatCLI(name: String, input: String, range: String, outPath: String) -> Int32 {
        guard let fmt = Format(rawValue: name) else {
            FileHandle.standardError.write("unknown format: \(name)\n".data(using: .utf8)!)
            return 2
        }
        let parts = range.split(separator: "-")
        guard parts.count == 2,
              let lo = Int(parts[0]), let hi = Int(parts[1]) else {
            FileHandle.standardError.write("bad range: \(range)\n".data(using: .utf8)!)
            return 2
        }
        let result = fmt.apply(to: input, range: lo..<hi)
        return write(result, to: outPath)
    }

    static func selftestStatusItem() -> Int32 {
        // Need NSApp + accessory policy before NSStatusBar accepts a button.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let ok = item.button != nil
        print(ok ? "statusitem=ok" : "statusitem=fail")
        return ok ? 0 : 1
    }

    static func selftestWindow() -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let c = DocumentWindowController(content: "# Hello\n\nworld")
        guard let split = c.window?.contentViewController as? NSSplitViewController else {
            print("split=fail editor=fail preview=fail")
            return 1
        }
        let items = split.splitViewItems
        let leftHasEditor = items.first.map { item in
            item.viewController.view.isKind(of: NSScrollView.self) ||
            item.viewController.view.subviews.contains(where: { $0 is NSTextView })
        } ?? false
        // The editor's view IS the scroll view (we set it directly), so check that.
        let editorOk = (items.first?.viewController.view as? NSScrollView)?.documentView is NSTextView
        let previewOk = items.count >= 2 && (items[1].viewController.view.className.contains("WKWebView") ||
                                             type(of: items[1].viewController.view).description().contains("WKWebView"))
        let splitOk = items.count == 2
        let editorFinal = editorOk || leftHasEditor
        print("split=\(splitOk ? "ok" : "fail") editor=\(editorFinal ? "ok" : "fail") preview=\(previewOk ? "ok" : "fail")")
        return (splitOk && editorFinal && previewOk) ? 0 : 1
    }

    static func selftestMenu() -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let d = AppDelegate()
        // Trigger menu construction without going through the full launch sequence.
        d.installMenu()
        guard let main = NSApp.mainMenu else { print("Format(0)"); return 1 }
        guard let formatItem = main.items.first(where: { $0.submenu?.title == "Format" }),
              let formatMenu = formatItem.submenu else {
            print("Format(0)"); return 1
        }
        let fmtItems = formatMenu.items.filter { !$0.isSeparatorItem }
        let count = fmtItems.count
        var parts: [String] = ["Format(\(count))"]
        for fmt in Format.allCases {
            parts.append("\(fmt.rawValue)=\(fmt.shortcutSymbol)")
        }
        print(parts.joined(separator: " "))
        let titleSet = Set(fmtItems.map { $0.title })
        for fmt in Format.allCases where !titleSet.contains(fmt.displayName) {
            FileHandle.standardError.write("missing: \(fmt.displayName)\n".data(using: .utf8)!)
            return 1
        }
        return (count == Format.allCases.count) ? 0 : 1
    }

    static func selftestContextMenu() -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Need AppDelegate.shared so context-menu items have a target.
        let d = AppDelegate()
        AppDelegate.shared = d
        d.installMenu()

        let view = EditorTextView()
        // Synthesize a right-click event at (0,0) — needed only as a parameter.
        let evt = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: NSPoint(x: 0, y: 0),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1.0
        )!
        guard let menu = view.menu(for: evt) else {
            print("ctx=fail (no menu)"); return 1
        }
        let titles = menu.items.map { $0.title }
        // Find our three submenus
        guard let formatItem = menu.items.first(where: { $0.title == "Format" }),
              let formatSub = formatItem.submenu else {
            print("ctx=fail (no Format submenu) titles=\(titles)"); return 1
        }
        guard let findItem = menu.items.first(where: { $0.title == "Find" }),
              let findSub = findItem.submenu else {
            print("ctx=fail (no Find submenu) titles=\(titles)"); return 1
        }
        guard let fileItem = menu.items.first(where: { $0.title == "File" }),
              let fileSub = fileItem.submenu else {
            print("ctx=fail (no File submenu) titles=\(titles)"); return 1
        }
        let renderClip = menu.items.contains(where: { $0.title == "Render Clipboard" })

        let formatActions = formatSub.items.filter { !$0.isSeparatorItem }.count
        let findActions   = findSub.items.count
        let fileActions   = fileSub.items.count

        // Verify every Format case is represented
        let formatTitles = Set(formatSub.items.map { $0.title })
        for fmt in Format.allCases where !formatTitles.contains(fmt.displayName) {
            print("ctx=fail missing format=\(fmt.displayName)"); return 1
        }
        // Verify each format item resolves to AppDelegate
        let formatTargetsOK = formatSub.items.filter { !$0.isSeparatorItem }
            .allSatisfy { $0.target === AppDelegate.shared }

        let ok = formatActions == Format.allCases.count
              && findActions   == 5
              && fileActions   == 5
              && renderClip
              && formatTargetsOK
        print("ctx=\(ok ? "ok" : "fail") format=\(formatActions) find=\(findActions) file=\(fileActions) clipboard=\(renderClip ? "ok" : "missing") format_targets=\(formatTargetsOK ? "ok" : "fail")")
        return ok ? 0 : 1
    }

    static func selftestFindMenu() -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let d = AppDelegate()
        d.installMenu()
        guard let main = NSApp.mainMenu,
              let editItem = main.items.first(where: { $0.submenu?.title == "Edit" }),
              let editMenu = editItem.submenu else {
            print("find=fail (no edit menu)"); return 1
        }
        guard let findRoot = editMenu.items.first(where: { $0.title == "Find" }),
              let findSub = findRoot.submenu else {
            print("find=fail (no find submenu)"); return 1
        }
        let titles = findSub.items.map { $0.title }
        let need = ["Find…", "Find and Replace…", "Find Next", "Find Previous", "Use Selection for Find"]
        for n in need where !titles.contains(n) {
            print("find=fail missing=\(n)"); return 1
        }
        // Verify shortcuts on the two key items
        let findItem = findSub.items.first(where: { $0.title == "Find…" })!
        let replItem = findSub.items.first(where: { $0.title == "Find and Replace…" })!
        let findOK = findItem.keyEquivalent == "f" && findItem.keyEquivalentModifierMask == .command
        let replOK = replItem.keyEquivalent == "f" && replItem.keyEquivalentModifierMask == [.command, .option]
        print("find=ok items=\(need.count) find_shortcut=\(findOK ? "ok" : "fail") replace_shortcut=\(replOK ? "ok" : "fail")")
        return (findOK && replOK) ? 0 : 1
    }

    static func selftestSave(inputPath: String, append: String, outPath: String) -> Int32 {
        do {
            let s = try String(contentsOfFile: inputPath, encoding: .utf8)
            // Trim trailing newline so "# Roundtrip\n" + " edited" -> "# Roundtrip edited"
            let base = s.hasSuffix("\n") ? String(s.dropLast()) : s
            let updated = base + append
            try updated.write(toFile: outPath, atomically: true, encoding: .utf8)
            return 0
        } catch {
            FileHandle.standardError.write("save failed: \(error)\n".data(using: .utf8)!)
            return 1
        }
    }

    private static func write(_ s: String, to path: String) -> Int32 {
        if path == "-" {
            FileHandle.standardOutput.write(s.data(using: .utf8) ?? Data())
            return 0
        }
        do {
            try s.write(toFile: path, atomically: true, encoding: .utf8)
            return 0
        } catch {
            FileHandle.standardError.write("write failed: \(error)\n".data(using: .utf8)!)
            return 1
        }
    }
}
