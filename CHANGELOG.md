# Changelog

All notable changes to SimpleMD are documented here. Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] — 2026-05-08

### Added
- Native macOS Markdown editor with always-warm menu-bar process and auto-launch on login (`SMAppService`).
- Editor split view: source on the left (`NSTextView`), live HTML preview on the right (`WKWebView`). Follows system light/dark.
- CommonMark + GFM support: headings 1–6, bold, italic, strikethrough, inline code, fenced code blocks, ordered/unordered/task lists, blockquotes, links, images, horizontal rules, GFM tables (with column alignment).
- Format menu (19 entries) with conventional shortcuts (⌘B, ⌘I, ⌘⇧X, ⌘1–6, etc.) and matching items in the right-click context menu.
- Find / Replace via NSTextView's built-in find bar (⌘F · ⌘⌥F · ⌘G · ⌘⇧G · ⌘E) plus Jump to Selection (⌘J).
- Right-click context menu with every app action: standard Edit, Format submenu, Find submenu, File submenu, Render Clipboard.
- "Render Clipboard" (the always-warm differentiator): one click in the menu bar opens a window rendering whatever Markdown is on the clipboard.
- Recent Files (last 5) in both File menu and menu-bar dropdown.
- **DOCX export**: `File → Export to Word (.docx)…` (⌘⇧E), context menu, and `--export-docx` CLI. Produces valid OOXML with Heading 1–6 styles, hyperlinks (with relationships), code blocks, blockquotes, lists, task lists with ☐/☑ glyphs, GFM tables, and horizontal rules. Zero non-system runtime dependencies — packaged via `/usr/bin/zip`.
- Headless CLI modes: `--render`, `--render-clipboard`, `--apply-format`, `--export-docx`, plus the full self-test family (`--selftest-{statusitem,window,menu,find,contextmenu,save}`).
- File-backed diagnostic log at `~/Library/Logs/SimpleMD/simplemd.log` (sidesteps macOS 14+ `<private>` redaction in `os_log`).
- 87-check contract suite covering structural correctness, format-action output, menu wiring, DOCX validity, and an end-to-end user-path verification (open file in Finder → window appears → `WKWebView didFinish` fires).
