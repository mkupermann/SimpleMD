// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {

    static weak var shared: AppDelegate?

    var statusItem: NSStatusItem?
    var controllers: [DocumentWindowController] = []
    var recentURLs: [URL] = []

    private let recentDefaultsKey = "SimpleMD.recentURLs"
    private let recentLimit = 5

    func applicationDidFinishLaunching(_ note: Notification) {
        AppDelegate.shared = self
        NSApp.setActivationPolicy(.accessory) // menu-bar app, no Dock icon

        // Restore recents
        if let arr = UserDefaults.standard.array(forKey: recentDefaultsKey) as? [String] {
            recentURLs = arr.compactMap { URL(string: $0) }
        }

        installMenu()
        installStatusItem()
        registerLoginItem()
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        SMLog("openFiles count=\(filenames.count) files=\(filenames)")
        for f in filenames { openFile(URL(fileURLWithPath: f)) }
        sender.reply(toOpenOrPrint: .success)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        SMLog("application(open:) count=\(urls.count) urls=\(urls.map(\.path))")
        for u in urls { openFile(u) }
    }

    func openFile(_ url: URL) {
        SMLog("openFile url=\(url.path)")
        let c = DocumentWindowController()
        do {
            try c.load(url: url)
            controllers.append(c)
            c.showWindow(nil)
            c.window?.makeKeyAndOrderFront(nil)
            c.window?.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            SMLog("openFile shown windowVisible=\(c.window?.isVisible ?? false) frame=\(c.window?.frame ?? .zero)")
        } catch {
            SMLog("openFile FAILED: \(error)")
            NSAlert(error: error).runModal()
        }
    }

    func newDocument() {
        let c = DocumentWindowController(content: "", fileURL: nil)
        controllers.append(c)
        c.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func openDocumentDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            .plainText
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { openFile(url) }
    }

    func controllerClosed(_ c: DocumentWindowController) {
        controllers.removeAll { $0 === c }
    }

    func recordRecent(_ url: URL) {
        recentURLs.removeAll { $0 == url }
        recentURLs.insert(url, at: 0)
        if recentURLs.count > recentLimit { recentURLs.removeLast(recentURLs.count - recentLimit) }
        UserDefaults.standard.set(recentURLs.map { $0.absoluteString }, forKey: recentDefaultsKey)
        rebuildRecentMenu()
    }

    // MARK: - Menu

    var fileMenu: NSMenu!
    var recentMenu: NSMenu!
    var formatMenu: NSMenu!

    func installMenu() {
        let main = NSMenu()
        NSApp.mainMenu = main

        // App menu
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(NSMenuItem(title: "About SimpleMD", action: #selector(showAbout), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit SimpleMD", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        // File menu
        let fileItem = NSMenuItem(); main.addItem(fileItem)
        fileMenu = NSMenu(title: "File")
        fileItem.submenu = fileMenu
        fileMenu.addItem(NSMenuItem(title: "New", action: #selector(menuNew), keyEquivalent: "n"))
        let openItem = NSMenuItem(title: "Open…", action: #selector(menuOpen), keyEquivalent: "o")
        fileMenu.addItem(openItem)
        let recentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        recentMenu = NSMenu(title: "Open Recent")
        recentItem.submenu = recentMenu
        fileMenu.addItem(recentItem)
        fileMenu.addItem(.separator())
        let saveItem = NSMenuItem(title: "Save", action: #selector(menuSave), keyEquivalent: "s")
        fileMenu.addItem(saveItem)
        let saveAsItem = NSMenuItem(title: "Save As…", action: #selector(menuSaveAs), keyEquivalent: "S")
        saveAsItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(saveAsItem)
        fileMenu.addItem(.separator())
        let exportItem = NSMenuItem(title: "Export to Word (.docx)…", action: #selector(menuExportDocx), keyEquivalent: "e")
        exportItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(exportItem)
        fileMenu.addItem(.separator())
        let closeItem = NSMenuItem(title: "Close Window", action: #selector(menuCloseWindow), keyEquivalent: "w")
        fileMenu.addItem(closeItem)
        rebuildRecentMenu()

        // Edit menu (undo/cut/copy/paste handled by responder chain)
        let editItem = NSMenuItem(); main.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editItem.submenu = editMenu
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenu.addItem(.separator())

        // Find submenu — uses NSTextView's built-in find bar (Cmd+F shows it; with Replace toggle).
        let findRoot = NSMenuItem(title: "Find", action: nil, keyEquivalent: "")
        let findSub = NSMenu(title: "Find")
        findRoot.submenu = findSub
        editMenu.addItem(findRoot)

        let findItem = NSMenuItem(title: "Find…",
            action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "f")
        findItem.tag = NSTextFinder.Action.showFindInterface.rawValue
        findSub.addItem(findItem)

        let findReplace = NSMenuItem(title: "Find and Replace…",
            action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "f")
        findReplace.keyEquivalentModifierMask = [.command, .option]
        findReplace.tag = NSTextFinder.Action.showReplaceInterface.rawValue
        findSub.addItem(findReplace)

        let findNext = NSMenuItem(title: "Find Next",
            action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "g")
        findNext.tag = NSTextFinder.Action.nextMatch.rawValue
        findSub.addItem(findNext)

        let findPrev = NSMenuItem(title: "Find Previous",
            action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "G")
        findPrev.keyEquivalentModifierMask = [.command, .shift]
        findPrev.tag = NSTextFinder.Action.previousMatch.rawValue
        findSub.addItem(findPrev)

        let findUseSel = NSMenuItem(title: "Use Selection for Find",
            action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "e")
        findUseSel.tag = NSTextFinder.Action.setSearchString.rawValue
        findSub.addItem(findUseSel)

        let jumpToSel = NSMenuItem(title: "Jump to Selection",
            action: #selector(NSResponder.centerSelectionInVisibleArea(_:)), keyEquivalent: "j")
        editMenu.addItem(jumpToSel)

        // Format menu — exact ordering & shortcuts the contract checks for
        let formatItem = NSMenuItem(); main.addItem(formatItem)
        formatMenu = NSMenu(title: "Format")
        formatItem.submenu = formatMenu
        for fmt in Format.allCases {
            let (key, mods) = fmt.keyEquivalent
            let mi = NSMenuItem(title: fmt.displayName, action: #selector(menuApplyFormat(_:)), keyEquivalent: key)
            mi.keyEquivalentModifierMask = mods
            mi.tag = Format.allCases.firstIndex(of: fmt)!
            mi.representedObject = fmt.rawValue
            formatMenu.addItem(mi)
            if fmt.trailingSeparator { formatMenu.addItem(.separator()) }
        }

        // Window menu (standard)
        let windowItem = NSMenuItem(); main.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu
    }

    func rebuildRecentMenu() {
        guard let m = recentMenu else { return }
        m.removeAllItems()
        if recentURLs.isEmpty {
            m.addItem(NSMenuItem(title: "No Recent Files", action: nil, keyEquivalent: ""))
        } else {
            for u in recentURLs {
                let mi = NSMenuItem(title: u.lastPathComponent, action: #selector(menuOpenRecent(_:)), keyEquivalent: "")
                mi.representedObject = u
                m.addItem(mi)
            }
            m.addItem(.separator())
            m.addItem(NSMenuItem(title: "Clear Recents", action: #selector(menuClearRecents), keyEquivalent: ""))
        }
    }

    @objc func showAbout() { NSApp.orderFrontStandardAboutPanel(nil) }
    @objc func menuNew() { newDocument() }
    @objc func menuOpen() { openDocumentDialog() }
    @objc func menuOpenRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        openFile(url)
    }
    @objc func menuClearRecents() {
        recentURLs.removeAll()
        UserDefaults.standard.removeObject(forKey: recentDefaultsKey)
        rebuildRecentMenu()
    }
    @objc func menuSave() {
        if let c = currentController() { do { try c.save() } catch { NSAlert(error: error).runModal() } }
    }
    @objc func menuSaveAs() {
        if let c = currentController() { do { try c.saveAs() } catch { NSAlert(error: error).runModal() } }
    }
    @objc func menuCloseWindow() {
        currentController()?.window?.performClose(nil)
    }
    @objc func menuExportDocx() {
        guard let c = currentController() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "docx") ?? UTType.data
        ]
        let suggested = (c.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled") + ".docx"
        panel.nameFieldStringValue = suggested
        panel.title = "Export to Word"
        panel.message = "Choose where to save the .docx file."
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try DocxWriter.write(markdown: c.editor.string, to: url)
                SMLog("exportDocx ok dest=\(url.path) bytes=\((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? -1)")
            } catch {
                SMLog("exportDocx FAILED: \(error)")
                NSAlert(error: error).runModal()
            }
        }
    }
    @objc func menuApplyFormat(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let fmt = Format(rawValue: raw),
              let c = currentController() else { return }
        c.applyFormat(fmt)
    }

    private func currentController() -> DocumentWindowController? {
        if let kw = NSApp.keyWindow, let c = controllers.first(where: { $0.window === kw }) { return c }
        return controllers.last
    }

    // MARK: - Status bar

    func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // Use a simple system symbol so we don't depend on external assets
            if let img = NSImage(systemSymbolName: "doc.richtext", accessibilityDescription: "SimpleMD") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "MD"
            }
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "New Document", action: #selector(menuNew), keyEquivalent: "n"))
        menu.addItem(NSMenuItem(title: "Open…", action: #selector(menuOpen), keyEquivalent: "o"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Render Clipboard", action: #selector(menuRenderClipboard), keyEquivalent: "v"))
        menu.addItem(.separator())
        let recent = NSMenuItem(title: "Recent", action: nil, keyEquivalent: "")
        let rm = NSMenu()
        recent.submenu = rm
        for u in recentURLs {
            let mi = NSMenuItem(title: u.lastPathComponent, action: #selector(menuOpenRecent(_:)), keyEquivalent: "")
            mi.representedObject = u
            rm.addItem(mi)
        }
        if recentURLs.isEmpty {
            rm.addItem(NSMenuItem(title: "(none)", action: nil, keyEquivalent: ""))
        }
        menu.addItem(recent)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit SimpleMD", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        self.statusItem = item
    }

    @objc func menuRenderClipboard() {
        let pb = NSPasteboard.general
        let s = pb.string(forType: .string) ?? ""
        let c = DocumentWindowController(content: s, fileURL: nil)
        controllers.append(c)
        c.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Login item

    func registerLoginItem() {
        // SMAppService.mainApp is macOS 13+; we're on macOS 26.
        if #available(macOS 13.0, *) {
            let svc = SMAppService.mainApp
            do {
                if svc.status != .enabled { try svc.register() }
            } catch {
                // Non-fatal: the app still works, just won't auto-launch on login.
                NSLog("SimpleMD: SMAppService.register failed: \(error)")
            }
        }
    }
}
