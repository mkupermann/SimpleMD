// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import Foundation

enum Format: String, CaseIterable {
    case bold, italic, strikethrough, code, link, image
    case h1, h2, h3, h4, h5, h6
    case ul, ol, taskList, quote, codeblock
    case hr, table

    /// Apply this format to `text` selecting `range` (UTF-16 offsets, end-exclusive).
    /// Returns the full new text. The selection is the slice that the user "highlighted";
    /// for line-level formats we expand to whole lines first.
    func apply(to text: String, range: Range<Int>) -> String {
        let scalars = Array(text)
        let lo = max(0, min(range.lowerBound, scalars.count))
        let hi = max(lo, min(range.upperBound, scalars.count))
        let pre = String(scalars[0..<lo])
        let sel = String(scalars[lo..<hi])
        let post = String(scalars[hi..<scalars.count])

        switch self {
        case .bold:          return pre + "**\(sel)**" + post
        case .italic:        return pre + "*\(sel)*" + post
        case .strikethrough: return pre + "~~\(sel)~~" + post
        case .code:          return pre + "`\(sel)`" + post
        case .link:          return pre + "[\(sel)](url)" + post
        case .image:         return pre + "![\(sel.isEmpty ? "alt" : sel)](url)" + post
        case .h1, .h2, .h3, .h4, .h5, .h6:
            let n: Int = {
                switch self {
                case .h1: return 1; case .h2: return 2; case .h3: return 3
                case .h4: return 4; case .h5: return 5; case .h6: return 6
                default: return 1
                }
            }()
            let prefix = String(repeating: "#", count: n) + " "
            return Self.prefixSelectedLines(text: text, lo: lo, hi: hi, prefix: prefix)
        case .ul:
            return Self.prefixSelectedLines(text: text, lo: lo, hi: hi, prefix: "- ")
        case .ol:
            return Self.numberedLines(text: text, lo: lo, hi: hi)
        case .taskList:
            return Self.prefixSelectedLines(text: text, lo: lo, hi: hi, prefix: "- [ ] ")
        case .quote:
            return Self.prefixSelectedLines(text: text, lo: lo, hi: hi, prefix: "> ")
        case .codeblock:
            let (lineLo, lineHi) = Self.expandToLines(text: text, lo: lo, hi: hi)
            let body = String(scalars[lineLo..<lineHi])
            return String(scalars[0..<lineLo]) + "```\n" + body + (body.hasSuffix("\n") ? "" : "\n") + "```" + String(scalars[lineHi..<scalars.count])
        case .hr:
            // Insert horizontal rule on its own line at the start of the current line range.
            let (lineLo, _) = Self.expandToLines(text: text, lo: lo, hi: hi)
            let prefix = String(scalars[0..<lineLo])
            let suffix = String(scalars[lineLo..<scalars.count])
            let nlBefore = (prefix.isEmpty || prefix.hasSuffix("\n")) ? "" : "\n"
            return prefix + nlBefore + "---\n" + suffix
        case .table:
            // Insert a 2x2 starter table on its own block.
            let (lineLo, _) = Self.expandToLines(text: text, lo: lo, hi: hi)
            let prefix = String(scalars[0..<lineLo])
            let suffix = String(scalars[lineLo..<scalars.count])
            let nlBefore = (prefix.isEmpty || prefix.hasSuffix("\n")) ? "" : "\n"
            let tbl = "| Column 1 | Column 2 |\n| --- | --- |\n| Cell 1 | Cell 2 |\n"
            return prefix + nlBefore + tbl + suffix
        }
    }

    private static func prefixSelectedLines(text: String, lo: Int, hi: Int, prefix: String) -> String {
        let scalars = Array(text)
        let (lineLo, lineHi) = expandToLines(text: text, lo: lo, hi: hi)
        let body = String(scalars[lineLo..<lineHi])
        let transformed = body.split(separator: "\n", omittingEmptySubsequences: false)
            .map { prefix + $0 }.joined(separator: "\n")
        return String(scalars[0..<lineLo]) + transformed + String(scalars[lineHi..<scalars.count])
    }

    private static func numberedLines(text: String, lo: Int, hi: Int) -> String {
        let scalars = Array(text)
        let (lineLo, lineHi) = expandToLines(text: text, lo: lo, hi: hi)
        let body = String(scalars[lineLo..<lineHi])
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
        var n = 1
        let transformed = lines.map { line -> String in
            let r = "\(n). \(line)"; n += 1; return r
        }.joined(separator: "\n")
        return String(scalars[0..<lineLo]) + transformed + String(scalars[lineHi..<scalars.count])
    }

    private static func expandToLines(text: String, lo: Int, hi: Int) -> (Int, Int) {
        let scalars = Array(text)
        var s = lo
        while s > 0, scalars[s - 1] != "\n" { s -= 1 }
        var e = hi
        while e < scalars.count, scalars[e] != "\n" { e += 1 }
        return (s, e)
    }

    var displayName: String {
        switch self {
        case .bold: return "Bold"
        case .italic: return "Italic"
        case .strikethrough: return "Strikethrough"
        case .code: return "Inline Code"
        case .link: return "Link"
        case .image: return "Image"
        case .h1: return "Heading 1"
        case .h2: return "Heading 2"
        case .h3: return "Heading 3"
        case .h4: return "Heading 4"
        case .h5: return "Heading 5"
        case .h6: return "Heading 6"
        case .ul: return "Bulleted List"
        case .ol: return "Numbered List"
        case .taskList: return "Task List"
        case .quote: return "Blockquote"
        case .codeblock: return "Code Block"
        case .hr: return "Horizontal Rule"
        case .table: return "Table"
        }
    }

    /// Insert separator AFTER this item in the menu (visual grouping).
    var trailingSeparator: Bool {
        switch self {
        case .image, .h6, .taskList, .codeblock: return true
        default: return false
        }
    }

    var keyEquivalent: (String, NSEventModifierFlags) {
        // Avoiding ⌘E (reserved by macOS for "Use Selection for Find") and ⌘F/G/H/⌥F (Find family).
        switch self {
        case .bold:          return ("b", .command)
        case .italic:        return ("i", .command)
        case .strikethrough: return ("x", [.command, .shift])
        case .code:          return ("c", [.command, .shift])
        case .link:          return ("k", .command)
        case .image:         return ("i", [.command, .shift])
        case .h1:            return ("1", .command)
        case .h2:            return ("2", .command)
        case .h3:            return ("3", .command)
        case .h4:            return ("4", .command)
        case .h5:            return ("5", .command)
        case .h6:            return ("6", .command)
        case .ul:            return ("8", [.command, .shift])
        case .ol:            return ("7", [.command, .shift])
        case .taskList:      return ("l", [.command, .shift])
        case .quote:         return ("b", [.command, .shift])
        case .codeblock:     return ("k", [.command, .shift])
        case .hr:            return ("-", [.command, .shift])
        case .table:         return ("t", [.command, .option])
        }
    }

    /// Symbol used by --selftest-menu output (matches the contract regex).
    var shortcutSymbol: String {
        let (key, mods) = keyEquivalent
        var s = ""
        if mods.contains(.command) { s += "⌘" }
        if mods.contains(.shift)   { s += "⇧" }
        if mods.contains(.option)  { s += "⌥" }
        if mods.contains(.control) { s += "⌃" }
        s += key.uppercased()
        return s
    }
}

#if canImport(AppKit)
import AppKit
typealias NSEventModifierFlags = NSEvent.ModifierFlags
#else
struct NSEventModifierFlags: OptionSet {
    let rawValue: Int
    static let command = NSEventModifierFlags(rawValue: 1 << 0)
    static let shift   = NSEventModifierFlags(rawValue: 1 << 1)
    static let option  = NSEventModifierFlags(rawValue: 1 << 2)
    static let control = NSEventModifierFlags(rawValue: 1 << 3)
}
#endif
