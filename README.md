# SimpleMD

[![CI](https://github.com/mkupermann/SimpleMD/actions/workflows/ci.yml/badge.svg)](https://github.com/mkupermann/SimpleMD/actions/workflows/ci.yml)
[![Release](https://github.com/mkupermann/SimpleMD/actions/workflows/release.yml/badge.svg)](https://github.com/mkupermann/SimpleMD/actions/workflows/release.yml)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-lightgrey.svg)](https://www.apple.com/macos)
[![Apple Silicon](https://img.shields.io/badge/arch-arm64-success.svg)](#)

A native, always-warm Markdown editor for macOS. Single Swift binary, zero non-system runtime dependencies, registers itself as the default `.md` handler, and exports to Word (.docx) without Pandoc.

## Why this exists

Most Markdown apps on macOS cold-start every time you double-click a file, ship as Electron blobs, or fail Gatekeeper because they're no longer maintained. SimpleMD is the alternative: ~1500 lines of Swift, runs in the menu bar permanently so opening a `.md` is instant, and the entire stack is system frameworks — `AppKit`, `WebKit`, `ServiceManagement`, `UniformTypeIdentifiers`. No Electron, no third-party Swift packages, no Homebrew runtime deps.

## Features

### Editor

- Split view: monospaced source editor on the left, live-rendered HTML preview on the right.
- Follows system light/dark automatically. Reading-quality typography (system fonts, generous margins, 1.65 line-height).
- Live preview re-renders on every keystroke. No save needed.
- Window opens on the screen the mouse pointer is currently on (multi-display friendly).

### Markdown support (CommonMark + GFM)

| Feature | Markdown | Rendered as |
|---|---|---|
| Headings | `#` … `######` | `<h1>` … `<h6>` |
| Bold / Italic | `**x**` / `*x*` | `<strong>` / `<em>` |
| Strikethrough | `~~x~~` | `<del>` |
| Inline / block code | `` `x` `` / ` ```lang ` | `<code>` / `<pre><code>` |
| Links | `[text](url)` | `<a href>` |
| Images | `![alt](url)` | `<img>` |
| Lists | `- item`, `1. item`, `- [ ] task` | `<ul>` / `<ol>` / task list with checkboxes |
| Blockquote | `> line` | `<blockquote>` |
| Horizontal rule | `---` | `<hr>` |
| Tables | GFM `\| col \| col \|` with `:---:` alignment | `<table>` |

### Format menu (19 actions, all keyboard-driven)

| Group | Items | Shortcuts |
|---|---|---|
| Inline | Bold · Italic · Strikethrough · Inline Code · Link · Image | ⌘B · ⌘I · ⌘⇧X · ⌘⇧C · ⌘K · ⌘⇧I |
| Headings | H1 – H6 | ⌘1 – ⌘6 |
| Lists | Bulleted · Numbered · Task | ⌘⇧8 · ⌘⇧7 · ⌘⇧L |
| Blocks | Blockquote · Code Block | ⌘⇧B · ⌘⇧K |
| Other | Horizontal Rule · Table | ⌘⇧- · ⌘⌥T |

### Find / Replace

NSTextView's native find bar with incremental search:

| Action | Shortcut |
|---|---|
| Find | ⌘F |
| Find and Replace | ⌘⌥F |
| Find Next | ⌘G |
| Find Previous | ⌘⇧G |
| Use Selection for Find | ⌘E |
| Jump to Selection | ⌘J |

### Right-click context menu

Right-click anywhere in the editor for:

- Standard Edit (Cut · Copy · Paste · Look Up · Spelling · Speech — provided by macOS)
- **Format ▶** all 19 format actions
- **Find ▶** all five find/replace actions
- **File ▶** New · Open · Save · Save As · **Export to Word**
- Render Clipboard

### File operations

- New (⌘N), Open (⌘O), Save (⌘S), Save As (⌘⇧S), Open Recent (last 5).
- Default handler for `.md` and `.markdown` — double-click in Finder routes through the always-warm process.

### Always-on menu bar

Click the document icon in the menu bar (top-right) for:

- New Document, Open…
- **Render Clipboard** — paste-less preview of any Markdown text on your clipboard
- Recent files
- Quit

### Auto-launch

Registers via `SMAppService` on first run. After a reboot, SimpleMD is back in your menu bar before you reach for the trackpad.

### Word (.docx) export

`File → Export to Word (.docx)…` (⌘⇧E) writes a valid Office Open XML document. Recognized by Word, Pages, LibreOffice, and Google Docs. Translates:

- Heading levels 1–6 (each with their own style + spacing)
- Bold, italic, strikethrough (combinable)
- Inline code (Menlo runs)
- Code blocks (Code paragraph style with grey background)
- Real `<w:hyperlink>` with proper external relationships
- Bulleted and numbered lists (real numbering definitions, not text bullets)
- Task lists rendered with `☐` and `☑` glyphs
- Blockquotes (Quote style, italic, indented)
- GFM tables (with bold header row)
- Horizontal rules (paragraph with bottom border)

Implementation: ~370 lines of Swift, packaged via `/usr/bin/zip` (system tool, no Pandoc needed).

## Installation

### Download a release (recommended)

Each [tagged release](https://github.com/mkupermann/SimpleMD/releases) ships a pre-built `SimpleMD.app.zip`.

```bash
# Download the latest release
gh release download --repo mkupermann/SimpleMD --pattern 'SimpleMD.app.zip'
unzip SimpleMD.app.zip -d /Applications/

# Ad-hoc signed binaries downloaded over the web get a quarantine flag.
# Remove it once and the app launches cleanly forever after.
xattr -cr /Applications/SimpleMD.app

# Set as default handler for .md / .markdown
brew install duti  # one-time, if not installed
duti -s com.kupermann.simplemd .md all
duti -s com.kupermann.simplemd .markdown all

# Launch (auto-registers SMAppService for login on next reboot)
open /Applications/SimpleMD.app
```

### Build from source

```bash
git clone https://github.com/mkupermann/SimpleMD.git
cd SimpleMD
./build.sh
cp -R build/SimpleMD.app /Applications/
codesign --force --deep --sign - /Applications/SimpleMD.app
duti -s com.kupermann.simplemd .md all
duti -s com.kupermann.simplemd .markdown all
open /Applications/SimpleMD.app
```

Requirements: macOS 13 (Ventura) or later, Xcode command-line tools (Swift 5.7+ ships with Xcode 14+). Works on Apple Silicon natively; Intel users can change the `-target` line in `build.sh` to a universal slice.

## CLI / headless

The same binary runs in headless mode for scripting, CI, or piping renders into a build:

```bash
BIN=/Applications/SimpleMD.app/Contents/MacOS/SimpleMD

# Markdown → HTML
"$BIN" --render path/to/file.md --out output.html

# Markdown on the clipboard → HTML
echo "# from clipboard" | pbcopy
"$BIN" --render-clipboard --out clip.html

# Markdown → DOCX
"$BIN" --export-docx --input note.md --out note.docx

# Apply a format action programmatically (also used by the editor menus)
"$BIN" --apply-format bold --in "hello" --range "0-5" --out -    # **hello**
"$BIN" --apply-format ul   --in $'a\nb' --range "0-3" --out -    # - a / - b
```

`--out -` writes to stdout. See `tests/run_contract.sh` for the full test suite.

## Architecture

```
src/
├── main.swift           CLI dispatch + GUI entry point
├── App.swift            NSApplicationDelegate · status bar · main + Edit + Format + File menus · SMAppService
├── Window.swift         DocumentWindowController (split view + live preview + WKNavigationDelegate)
├── EditorTextView.swift NSTextView subclass with right-click context menu
├── Markdown.swift       CommonMark + GFM → HTML converter (~280 LOC, no deps)
├── DocxWriter.swift     Markdown → OOXML + zip via /usr/bin/zip (~370 LOC, no deps)
├── Format.swift         Format enum (19 cases) + apply-to-selection logic + menu metadata
├── SelfTest.swift       Headless test entry points called from main.swift
├── Logger.swift         File-backed log (~/Library/Logs/SimpleMD/simplemd.log) — bypasses os_log <private>
└── Info.plist           CFBundleDocumentTypes · LSUIElement · UTI declarations
build.sh                 swiftc → bundle → ad-hoc codesign
tests/run_contract.sh    87-check verification suite
```

Why so few files: every component (parser, format applier, renderer, exporter, document model) is small enough to fit in one file. Adding files for the sake of separation would obscure the data flow without buying anything.

## Tests

The contract suite exercises three gates:

1. **Structural** — bundle exists, arm64-native, codesigned, declares the right UTIs, every selftest mode exits 0 with the expected output.
2. **Format actions + DOCX validity** — each of the 19 format actions produces the exact Markdown expected; the exported `.docx` is identifiable as Office Open XML by `file(1)`, contains all required parts, and `word/document.xml` carries the expected styles, runs, and hyperlink relationships.
3. **User-path** — clears the log, opens a real `.md` via `open` (the same way Finder does), waits, asserts the log records `openFile` → `load read N chars (N>0)` → `renderPreview body>0` → `windowVisible=true` → `WKWebView didFinish`. This was added after a regression where the structural checks were green but the window opened off-screen.

Run locally:

```bash
./tests/run_contract.sh
# Result: 87 passed, 0 failed
```

CI runs the structural + DOCX + headless checks on every push (no UI gate — the macOS GitHub runners can't bring windows forward).

## Roadmap

| Idea | Status |
|---|---|
| Universal (arm64 + x86_64) build | wanted — pull requests welcome |
| Outline / table-of-contents sidebar (toggle) | considered |
| Image embedding in DOCX export (today they're rendered as `[image: alt] (url)` + hyperlink) | considered |
| Footnotes (pandoc-style `[^1]`) | not yet |
| Mermaid / KaTeX in preview | won't do — would add bloat |
| LLM features ("AI summary", chat, etc.) | won't do — out of scope by design |
| Notarized Developer-ID release artifact | needs an Apple Developer account |

## Contributing

The contract test (`tests/run_contract.sh`) is the spec. Open a PR and the CI will tell you if you broke something. Style: match the surrounding code; no third-party Swift packages; keep the binary single-file.

For substantial features, open an issue first describing the user-facing change and how the contract should be extended.

## Acknowledgments

- Built with the [Anthropic Claude Code](https://claude.com/claude-code) `autonomous-prototype-build` skill.
- DOCX export uses the [Office Open XML](https://www.ecma-international.org/publications-and-standards/standards/ecma-376/) format directly, packaged via macOS's bundled `/usr/bin/zip`.
- The `<private>` log redaction workaround was discovered the hard way during a debugging session — see [`src/Logger.swift`](src/Logger.swift).

## License

[Apache License 2.0](LICENSE). See [`NOTICE`](NOTICE) for attribution.
