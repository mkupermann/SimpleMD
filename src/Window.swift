// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import AppKit
import WebKit

final class DocumentWindowController: NSWindowController, NSWindowDelegate, WKNavigationDelegate {

    let editor: EditorTextView
    let preview: WKWebView
    let scroll: NSScrollView
    var fileURL: URL?
    private var dirty = false

    init(content: String = "", fileURL: URL? = nil) {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true

        let textView = EditorTextView()
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.string = content
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        scroll.documentView = textView

        let webConfig = WKWebViewConfiguration()
        webConfig.preferences.javaScriptCanOpenWindowsAutomatically = false
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 720), configuration: webConfig)
        web.translatesAutoresizingMaskIntoConstraints = true
        web.autoresizingMask = [.width, .height]

        self.editor = textView
        self.preview = web
        self.scroll = scroll
        self.fileURL = fileURL

        let leftVC = NSViewController()
        leftVC.view = scroll
        let rightVC = NSViewController()
        rightVC.view = web

        let split = NSSplitViewController()
        let leftItem = NSSplitViewItem(viewController: leftVC)
        leftItem.minimumThickness = 220
        let rightItem = NSSplitViewItem(viewController: rightVC)
        rightItem.minimumThickness = 220
        split.addSplitViewItem(leftItem)
        split.addSplitViewItem(rightItem)
        split.splitView.dividerStyle = .thin

        // Choose a screen the user is actually looking at: the one with the mouse pointer,
        // falling back to NSScreen.main, then the first screen.
        let mouseLoc = NSEvent.mouseLocation
        let targetScreen: NSScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
            ?? NSScreen()
        let vis = targetScreen.visibleFrame
        let w: CGFloat = min(1100, vis.width - 80)
        let h: CGFloat = min(720,  vis.height - 80)
        let x = vis.origin.x + (vis.width  - w) / 2
        let y = vis.origin.y + (vis.height - h) / 2
        let contentRect = NSRect(x: x, y: y, width: w, height: h)

        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.contentViewController = split
        window.setFrame(NSRect(x: x, y: y, width: w, height: h + 28), display: false)
        window.title = fileURL?.lastPathComponent ?? "Untitled.md"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 600, height: 400)

        super.init(window: window)
        window.delegate = self
        web.navigationDelegate = self
        SMLog("DocumentWindowController.init screen=\(targetScreen.frame) target=\(contentRect)")

        // Live preview: re-render on every text change
        NotificationCenter.default.addObserver(self, selector: #selector(textDidChange(_:)),
                                               name: NSText.didChangeNotification, object: textView)
        textView.delegate = nil // NotificationCenter is enough for preview updates

        renderPreview()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc func textDidChange(_ note: Notification) {
        dirty = true
        updateTitle()
        renderPreview()
    }

    private func updateTitle() {
        let base = fileURL?.lastPathComponent ?? "Untitled.md"
        window?.title = dirty ? "• \(base)" : base
        window?.isDocumentEdited = dirty
    }

    private func renderPreview() {
        let body = Markdown.toHTML(editor.string)
        let html = Markdown.styledHTML(body: body, title: window?.title ?? "SimpleMD")
        let baseURL = fileURL?.deletingLastPathComponent()
        SMLog("renderPreview source.count=\(editor.string.count) body.count=\(body.count) html.count=\(html.count) base=\(baseURL?.path ?? "nil")")
        preview.loadHTMLString(html, baseURL: baseURL)
    }

    // MARK: - File ops
    func load(url: URL) throws {
        SMLog("load url=\(url.path)")
        let s = try String(contentsOf: url, encoding: .utf8)
        SMLog("load read \(s.count) chars")
        editor.string = s
        fileURL = url
        dirty = false
        updateTitle()
        renderPreview()
        AppDelegate.shared?.recordRecent(url)
    }

    func save() throws {
        guard let url = fileURL else { try saveAs(); return }
        try editor.string.data(using: .utf8)?.write(to: url, options: .atomic)
        dirty = false
        updateTitle()
    }

    func saveAs() throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md")!]
        panel.nameFieldStringValue = window?.title.replacingOccurrences(of: "• ", with: "") ?? "Untitled.md"
        if panel.runModal() == .OK, let url = panel.url {
            fileURL = url
            try save()
            AppDelegate.shared?.recordRecent(url)
        }
    }

    // MARK: - Format application
    func applyFormat(_ fmt: Format) {
        let r = editor.selectedRange()
        let lo = r.location
        let hi = r.location + r.length
        let newText = fmt.apply(to: editor.string, range: lo..<hi)
        // preserve undo support via NSTextView
        let nsText = newText as NSString
        let fullRange = NSRange(location: 0, length: (editor.string as NSString).length)
        if editor.shouldChangeText(in: fullRange, replacementString: nsText as String) {
            editor.textStorage?.replaceCharacters(in: fullRange, with: nsText as String)
            editor.didChangeText()
        }
        renderPreview()
    }

    func windowWillClose(_ notification: Notification) {
        AppDelegate.shared?.controllerClosed(self)
    }

    // MARK: - WKNavigationDelegate
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        SMLog("WKWebView didFinish — content rendered, frame=\(webView.frame)")
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        SMLog("WKWebView didFail navigation: \(error)")
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        SMLog("WKWebView didFailProvisional: \(error)")
    }
}
