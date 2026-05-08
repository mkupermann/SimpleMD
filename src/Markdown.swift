// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import Foundation

enum Markdown {

    static func toHTML(_ source: String) -> String {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var out: [String] = []
        var i = 0
        var inFence = false
        var fenceLang = ""
        var fenceBuf: [String] = []

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if inFence {
                if trimmed.hasPrefix("```") {
                    let cls = fenceLang.isEmpty ? "" : " class=\"language-\(escapeHTML(fenceLang))\""
                    let body = fenceBuf.map(escapeHTML).joined(separator: "\n")
                    out.append("<pre><code\(cls)>\(body)</code></pre>")
                    fenceBuf = []; fenceLang = ""; inFence = false
                } else {
                    fenceBuf.append(line)
                }
                i += 1; continue
            }

            if trimmed.hasPrefix("```") {
                inFence = true
                fenceLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                i += 1; continue
            }

            if trimmed.isEmpty { i += 1; continue }

            // Horizontal rule: line consisting of 3+ -, *, or _ (ignoring spaces)
            if isHRLine(trimmed) {
                out.append("<hr>")
                i += 1; continue
            }

            // Headings (# .. ######)
            if let h = parseHeading(trimmed) {
                out.append("<h\(h.level)>\(inline(h.text))</h\(h.level)>")
                i += 1; continue
            }

            // Tables (GFM): two consecutive lines starting with "|" where the second is a divider
            if line.contains("|"), i + 1 < lines.count, isTableDivider(lines[i + 1]) {
                let (block, consumed) = parseTable(lines: lines, start: i)
                out.append(block)
                i += consumed; continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                var buf: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix(">") {
                        var rest = String(t.dropFirst())
                        if rest.hasPrefix(" ") { rest.removeFirst() }
                        buf.append(rest)
                        i += 1
                    } else { break }
                }
                out.append("<blockquote><p>\(inline(buf.joined(separator: " ")))</p></blockquote>")
                continue
            }

            // Task list (- [ ] / - [x])  — handled as a special <ul> with checkboxes
            if isTaskItem(trimmed) {
                var items: [String] = []
                while i < lines.count, isTaskItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    let checked = t.hasPrefix("- [x]") || t.hasPrefix("- [X]")
                    let body = String(t.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    let cb = checked ? "<input type=\"checkbox\" checked disabled>" : "<input type=\"checkbox\" disabled>"
                    items.append("<li class=\"task\">\(cb) \(inline(body))</li>")
                    i += 1
                }
                out.append("<ul class=\"task-list\">\(items.joined())</ul>")
                continue
            }

            // Unordered list
            if isULItem(trimmed) {
                var items: [String] = []
                while i < lines.count, isULItem(lines[i].trimmingCharacters(in: .whitespaces)),
                      !isTaskItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    let item = String(t.dropFirst(2))
                    items.append("<li>\(inline(item))</li>")
                    i += 1
                }
                out.append("<ul>\(items.joined())</ul>")
                continue
            }

            // Ordered list
            if isOLItem(trimmed) {
                var items: [String] = []
                while i < lines.count, isOLItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if let dot = t.firstIndex(of: ".") {
                        let after = t.index(after: dot)
                        var item = String(t[after...])
                        if item.hasPrefix(" ") { item.removeFirst() }
                        items.append("<li>\(inline(item))</li>")
                    }
                    i += 1
                }
                out.append("<ol>\(items.joined())</ol>")
                continue
            }

            // Paragraph
            var pbuf: [String] = [line]
            i += 1
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.isEmpty { break }
                if t.hasPrefix("```") || t.hasPrefix("#") || t.hasPrefix(">") || isULItem(t) || isOLItem(t) || isTaskItem(t) || isHRLine(t) { break }
                if lines[i].contains("|") && i + 1 < lines.count && isTableDivider(lines[i + 1]) { break }
                pbuf.append(lines[i])
                i += 1
            }
            out.append("<p>\(inline(pbuf.joined(separator: " ")))</p>")
        }

        if inFence {
            out.append("<pre><code>\(fenceBuf.map(escapeHTML).joined(separator: "\n"))</code></pre>")
        }
        return out.joined(separator: "\n")
    }

    private static func parseHeading(_ s: String) -> (level: Int, text: String)? {
        var level = 0
        var idx = s.startIndex
        while idx < s.endIndex, s[idx] == "#", level < 6 {
            level += 1; idx = s.index(after: idx)
        }
        guard level >= 1, idx < s.endIndex, s[idx] == " " else { return nil }
        let text = String(s[s.index(after: idx)...])
        return (level, text)
    }

    private static func isHRLine(_ s: String) -> Bool {
        let t = s.replacingOccurrences(of: " ", with: "")
        guard t.count >= 3 else { return false }
        return t.allSatisfy { $0 == "-" } || t.allSatisfy { $0 == "*" } || t.allSatisfy { $0 == "_" }
    }

    private static func isULItem(_ s: String) -> Bool {
        return s.hasPrefix("- ") || s.hasPrefix("* ") || s.hasPrefix("+ ")
    }

    private static func isTaskItem(_ s: String) -> Bool {
        return s.hasPrefix("- [ ] ") || s.hasPrefix("- [x] ") || s.hasPrefix("- [X] ")
    }

    private static func isOLItem(_ s: String) -> Bool {
        guard let dot = s.firstIndex(of: ".") else { return false }
        let prefix = s[s.startIndex..<dot]
        guard !prefix.isEmpty, prefix.allSatisfy({ $0.isNumber }) else { return false }
        let after = s.index(after: dot)
        return after < s.endIndex && s[after] == " "
    }

    // MARK: - Tables (GFM minimal)

    private static func isTableDivider(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.contains("|") else { return false }
        let cells = splitTableRow(t)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let c = cell.trimmingCharacters(in: .whitespaces)
            // Each divider cell is something like ---, :---, ---:, :---:
            let stripped = c.replacingOccurrences(of: ":", with: "")
            return stripped.count >= 3 && stripped.allSatisfy { $0 == "-" }
        }
    }

    private static func splitTableRow(_ s: String) -> [String] {
        var t = s
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.components(separatedBy: "|")
    }

    private static func parseTable(lines: [String], start: Int) -> (html: String, consumed: Int) {
        let header = splitTableRow(lines[start].trimmingCharacters(in: .whitespaces)).map { $0.trimmingCharacters(in: .whitespaces) }
        let dividerCells = splitTableRow(lines[start + 1].trimmingCharacters(in: .whitespaces))
        let aligns: [String] = dividerCells.map { cell in
            let c = cell.trimmingCharacters(in: .whitespaces)
            let l = c.hasPrefix(":")
            let r = c.hasSuffix(":")
            switch (l, r) {
            case (true, true):   return "center"
            case (false, true):  return "right"
            case (true, false):  return "left"
            default:             return ""
            }
        }
        var rows: [[String]] = []
        var i = start + 2
        while i < lines.count {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if !trimmed.contains("|") || trimmed.isEmpty { break }
            rows.append(splitTableRow(trimmed).map { $0.trimmingCharacters(in: .whitespaces) })
            i += 1
        }
        var html = "<table><thead><tr>"
        for (idx, h) in header.enumerated() {
            let a = idx < aligns.count ? aligns[idx] : ""
            let style = a.isEmpty ? "" : " style=\"text-align:\(a)\""
            html += "<th\(style)>\(inline(h))</th>"
        }
        html += "</tr></thead><tbody>"
        for row in rows {
            html += "<tr>"
            for (idx, cell) in row.enumerated() {
                let a = idx < aligns.count ? aligns[idx] : ""
                let style = a.isEmpty ? "" : " style=\"text-align:\(a)\""
                html += "<td\(style)>\(inline(cell))</td>"
            }
            html += "</tr>"
        }
        html += "</tbody></table>"
        return (html, i - start)
    }

    // MARK: - Inline

    static func inline(_ s: String) -> String {
        var result = ""
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let c = chars[i]

            // Inline code
            if c == "`" {
                if let close = findClose(chars, from: i + 1, char: "`") {
                    let inner = String(chars[(i+1)..<close])
                    result += "<code>\(escapeHTML(inner))</code>"
                    i = close + 1; continue
                }
            }

            // Image
            if c == "!", i + 1 < chars.count, chars[i+1] == "[" {
                if let parsed = parseLink(chars, from: i + 1) {
                    let alt = escapeHTML(parsed.text)
                    let url = escapeAttr(parsed.url)
                    result += "<img src=\"\(url)\" alt=\"\(alt)\">"
                    i = parsed.end; continue
                }
            }

            // Link
            if c == "[" {
                if let parsed = parseLink(chars, from: i) {
                    let inner = inline(parsed.text)
                    let url = escapeAttr(parsed.url)
                    result += "<a href=\"\(url)\">\(inner)</a>"
                    i = parsed.end; continue
                }
            }

            // Strikethrough ~~x~~
            if c == "~", i + 1 < chars.count, chars[i+1] == "~" {
                if let close = findCloseStr(chars, from: i + 2, marker: "~~") {
                    let inner = String(chars[(i+2)..<close])
                    result += "<del>\(inline(inner))</del>"
                    i = close + 2; continue
                }
            }

            // Bold ** **  / __ __
            if (c == "*" || c == "_"), i + 1 < chars.count, chars[i+1] == c {
                let marker = String(c) + String(c)
                if let close = findCloseStr(chars, from: i + 2, marker: marker) {
                    let inner = String(chars[(i+2)..<close])
                    result += "<strong>\(inline(inner))</strong>"
                    i = close + 2; continue
                }
            }

            // Italic
            if c == "*" || c == "_" {
                if let close = findClose(chars, from: i + 1, char: c) {
                    let inner = String(chars[(i+1)..<close])
                    result += "<em>\(inline(inner))</em>"
                    i = close + 1; continue
                }
            }

            switch c {
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "&": result += "&amp;"
            default: result.append(c)
            }
            i += 1
        }
        return result
    }

    private static func findClose(_ chars: [Character], from: Int, char: Character) -> Int? {
        var i = from
        while i < chars.count {
            if chars[i] == char { return i }
            i += 1
        }
        return nil
    }

    private static func findCloseStr(_ chars: [Character], from: Int, marker: String) -> Int? {
        let m = Array(marker)
        var i = from
        while i + m.count <= chars.count {
            if Array(chars[i..<(i + m.count)]) == m { return i }
            i += 1
        }
        return nil
    }

    private static func parseLink(_ chars: [Character], from: Int) -> (text: String, url: String, end: Int)? {
        guard from < chars.count, chars[from] == "[" else { return nil }
        guard let textEnd = findClose(chars, from: from + 1, char: "]") else { return nil }
        guard textEnd + 1 < chars.count, chars[textEnd + 1] == "(" else { return nil }
        guard let urlEnd = findClose(chars, from: textEnd + 2, char: ")") else { return nil }
        let text = String(chars[(from+1)..<textEnd])
        let url = String(chars[(textEnd+2)..<urlEnd])
        return (text, url, urlEnd + 1)
    }

    static func escapeHTML(_ s: String) -> String {
        var r = ""
        for c in s {
            switch c {
            case "<": r += "&lt;"
            case ">": r += "&gt;"
            case "&": r += "&amp;"
            default: r.append(c)
            }
        }
        return r
    }

    static func escapeAttr(_ s: String) -> String {
        return escapeHTML(s).replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func styledHTML(body: String, title: String = "SimpleMD") -> String {
        return """
        <!DOCTYPE html><html><head><meta charset="utf-8"><title>\(escapeHTML(title))</title>
        <style>
        :root { color-scheme: light dark; }
        body { font-family: -apple-system, "SF Pro Text", system-ui, sans-serif;
               font-size: 16px; line-height: 1.65; max-width: 740px;
               margin: 48px auto; padding: 0 32px;
               color: #1a1a1a; background: #fefefe; }
        @media (prefers-color-scheme: dark) {
            body { color: #e8e8e8; background: #1a1a1a; }
            code { background: #2a2a2a; }
            pre { background: #0e0e0e; border-color: #333; }
            blockquote { color: #aaa; border-color: #444; }
            a { color: #6cb6ff; }
            table { border-color: #333; }
            th, td { border-color: #333; }
            th { background: #222; }
        }
        h1,h2,h3,h4,h5,h6 { font-weight: 600; line-height: 1.3; margin: 1.6em 0 0.6em; }
        h1 { font-size: 2em; border-bottom: 1px solid #ccc4; padding-bottom: 0.2em; }
        h2 { font-size: 1.5em; border-bottom: 1px solid #ccc4; padding-bottom: 0.2em; }
        h3 { font-size: 1.2em; }
        h4 { font-size: 1.05em; }
        h5 { font-size: 1em; color: #555; }
        h6 { font-size: 0.9em; color: #777; text-transform: uppercase; letter-spacing: 0.05em; }
        p { margin: 0.8em 0; }
        a { color: #0366d6; }
        code { font-family: "SF Mono", ui-monospace, Menlo, monospace;
               background: #f0f0f0; padding: 0.15em 0.35em; border-radius: 4px; font-size: 0.9em; }
        pre { background: #f6f6f6; border: 1px solid #e3e3e3; border-radius: 6px;
              padding: 12px 16px; overflow-x: auto; }
        pre code { background: transparent; padding: 0; font-size: 0.9em; }
        del { color: #888; text-decoration: line-through; }
        blockquote { border-left: 3px solid #ccc; margin: 1em 0; padding: 0.2em 1em; color: #555; }
        ul, ol { padding-left: 1.6em; }
        li { margin: 0.2em 0; }
        ul.task-list { list-style: none; padding-left: 0.4em; }
        li.task input { margin-right: 0.5em; transform: translateY(2px); }
        img { max-width: 100%; }
        hr { border: 0; border-top: 1px solid #ccc4; margin: 2em 0; }
        table { border-collapse: collapse; margin: 1em 0; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 6px 12px; text-align: left; }
        th { background: #fafafa; }
        </style></head><body>\(body)</body></html>
        """
    }
}
