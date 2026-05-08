// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Converts Markdown source to a DOCX file. Uses /usr/bin/zip for packaging
/// (system tool, no third-party dependencies). Output is a valid OOXML document
/// that opens in Word, Pages, LibreOffice, and Google Docs.
enum DocxWriter {

    static func write(markdown: String, to destination: URL) throws {
        let temp = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }

        let (documentXML, relsXML) = renderDocument(from: markdown)

        try Self.contentTypesXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("[Content_Types].xml"))
        try FileManager.default.createDirectory(at: temp.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try Self.rootRelsXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("_rels/.rels"))
        try FileManager.default.createDirectory(at: temp.appendingPathComponent("word/_rels"), withIntermediateDirectories: true)
        try documentXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("word/document.xml"))
        try relsXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("word/_rels/document.xml.rels"))
        try Self.stylesXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("word/styles.xml"))
        try Self.numberingXML.data(using: .utf8)!
            .write(to: temp.appendingPathComponent("word/numbering.xml"))

        // /usr/bin/zip -X -r dest.docx . from inside temp
        try? FileManager.default.removeItem(at: destination)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = temp
        zip.arguments = ["-X", "-q", "-r", destination.path, "[Content_Types].xml", "_rels", "word"]
        let err = Pipe(); zip.standardError = err
        try zip.run()
        zip.waitUntilExit()
        if zip.terminationStatus != 0 {
            let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "(no error output)"
            throw NSError(domain: "SimpleMD.Docx", code: Int(zip.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "zip failed: \(msg)"])
        }
    }

    // MARK: - Document body construction

    private static func renderDocument(from markdown: String) -> (documentXML: String, relsXML: String) {
        var hyperlinks: [(id: String, target: String)] = []
        let body = renderBody(markdown: markdown, hyperlinks: &hyperlinks)
        let documentXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <w:body>
        \(body)
        <w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>
        </w:body>
        </w:document>
        """
        var relEntries = ""
        for h in hyperlinks {
            relEntries += "<Relationship Id=\"\(h.id)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink\" Target=\"\(escapeAttr(h.target))\" TargetMode=\"External\"/>\n"
        }
        let relsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        <Relationship Id="rIdNumbering" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>
        \(relEntries)</Relationships>
        """
        return (documentXML, relsXML)
    }

    private static func renderBody(markdown: String, hyperlinks: inout [(id: String, target: String)]) -> String {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var out = ""
        var i = 0
        var hyperlinkCounter = 0
        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)

            if t.isEmpty { i += 1; continue }

            // Code fence
            if t.hasPrefix("```") {
                var code = ""
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code += lines[i] + "\n"
                    i += 1
                }
                if i < lines.count { i += 1 } // consume closing fence
                out += codeBlock(code: code)
                continue
            }

            // Horizontal rule
            if isHRLine(t) { out += hrParagraph(); i += 1; continue }

            // Headings
            if let h = parseHeading(t) {
                out += headingParagraph(level: h.level, content: h.text, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                i += 1; continue
            }

            // Tables (GFM)
            if line.contains("|"), i + 1 < lines.count, isTableDivider(lines[i + 1]) {
                let (xml, consumed) = renderTable(lines: lines, start: i, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                out += xml
                i += consumed
                continue
            }

            // Blockquote
            if t.hasPrefix(">") {
                var buf: [String] = []
                while i < lines.count {
                    let ti = lines[i].trimmingCharacters(in: .whitespaces)
                    if ti.hasPrefix(">") {
                        var rest = String(ti.dropFirst()); if rest.hasPrefix(" ") { rest.removeFirst() }
                        buf.append(rest); i += 1
                    } else { break }
                }
                out += quoteParagraph(content: buf.joined(separator: " "), hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                continue
            }

            // Task list
            if isTaskItem(t) {
                while i < lines.count, isTaskItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let ti = lines[i].trimmingCharacters(in: .whitespaces)
                    let checked = ti.hasPrefix("- [x]") || ti.hasPrefix("- [X]")
                    let body = String(ti.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    out += taskParagraph(checked: checked, content: body, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    i += 1
                }
                continue
            }

            // Unordered list
            if isULItem(t) {
                while i < lines.count, isULItem(lines[i].trimmingCharacters(in: .whitespaces)),
                      !isTaskItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let ti = lines[i].trimmingCharacters(in: .whitespaces)
                    let body = String(ti.dropFirst(2))
                    out += listParagraph(numId: 1, content: body, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    i += 1
                }
                continue
            }

            // Ordered list
            if isOLItem(t) {
                while i < lines.count, isOLItem(lines[i].trimmingCharacters(in: .whitespaces)) {
                    let ti = lines[i].trimmingCharacters(in: .whitespaces)
                    if let dot = ti.firstIndex(of: ".") {
                        let after = ti.index(after: dot)
                        var item = String(ti[after...]); if item.hasPrefix(" ") { item.removeFirst() }
                        out += listParagraph(numId: 2, content: item, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    }
                    i += 1
                }
                continue
            }

            // Paragraph (collect contiguous non-empty non-block lines)
            var pbuf: [String] = [line]
            i += 1
            while i < lines.count {
                let ti = lines[i].trimmingCharacters(in: .whitespaces)
                if ti.isEmpty { break }
                if ti.hasPrefix("```") || ti.hasPrefix("#") || ti.hasPrefix(">") || isULItem(ti) || isOLItem(ti) || isTaskItem(ti) || isHRLine(ti) { break }
                if lines[i].contains("|") && i + 1 < lines.count && isTableDivider(lines[i + 1]) { break }
                pbuf.append(lines[i]); i += 1
            }
            out += plainParagraph(content: pbuf.joined(separator: " "), hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        }
        return out
    }

    // MARK: - Block helpers

    private static func headingParagraph(level: Int, content: String,
                                         hyperlinks: inout [(id: String, target: String)],
                                         hyperlinkCounter: inout Int) -> String {
        let runs = renderRuns(content, base: .plain, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        return "<w:p><w:pPr><w:pStyle w:val=\"Heading\(level)\"/></w:pPr>\(runs)</w:p>\n"
    }
    private static func plainParagraph(content: String,
                                       hyperlinks: inout [(id: String, target: String)],
                                       hyperlinkCounter: inout Int) -> String {
        let runs = renderRuns(content, base: .plain, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        return "<w:p>\(runs)</w:p>\n"
    }
    private static func quoteParagraph(content: String,
                                       hyperlinks: inout [(id: String, target: String)],
                                       hyperlinkCounter: inout Int) -> String {
        let runs = renderRuns(content, base: .italicOnly, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        return "<w:p><w:pPr><w:pStyle w:val=\"Quote\"/></w:pPr>\(runs)</w:p>\n"
    }
    private static func listParagraph(numId: Int, content: String,
                                      hyperlinks: inout [(id: String, target: String)],
                                      hyperlinkCounter: inout Int) -> String {
        let runs = renderRuns(content, base: .plain, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        return "<w:p><w:pPr><w:pStyle w:val=\"ListParagraph\"/><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"\(numId)\"/></w:numPr></w:pPr>\(runs)</w:p>\n"
    }
    private static func taskParagraph(checked: Bool, content: String,
                                      hyperlinks: inout [(id: String, target: String)],
                                      hyperlinkCounter: inout Int) -> String {
        let mark = checked ? "☑ " : "☐ "
        let runs = renderRuns(mark + content, base: .plain, hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
        return "<w:p>\(runs)</w:p>\n"
    }
    private static func codeBlock(code: String) -> String {
        var paragraphs = ""
        for line in code.components(separatedBy: "\n") {
            paragraphs += "<w:p><w:pPr><w:pStyle w:val=\"Code\"/></w:pPr>"
            paragraphs += "<w:r><w:rPr><w:rFonts w:ascii=\"Menlo\" w:hAnsi=\"Menlo\" w:cs=\"Menlo\"/></w:rPr>"
            paragraphs += "<w:t xml:space=\"preserve\">\(escapeText(line))</w:t></w:r></w:p>\n"
        }
        return paragraphs
    }
    private static func hrParagraph() -> String {
        return "<w:p><w:pPr><w:pBdr><w:bottom w:val=\"single\" w:sz=\"6\" w:space=\"1\" w:color=\"AAAAAA\"/></w:pBdr></w:pPr></w:p>\n"
    }

    // MARK: - Tables

    private static func renderTable(lines: [String], start: Int,
                                    hyperlinks: inout [(id: String, target: String)],
                                    hyperlinkCounter: inout Int) -> (String, Int) {
        let header = splitTableRow(lines[start].trimmingCharacters(in: .whitespaces))
        var rows: [[String]] = []
        var i = start + 2
        while i < lines.count {
            let t = lines[i].trimmingCharacters(in: .whitespaces)
            if !t.contains("|") || t.isEmpty { break }
            rows.append(splitTableRow(t))
            i += 1
        }
        var xml = "<w:tbl><w:tblPr><w:tblStyle w:val=\"TableGrid\"/><w:tblW w:w=\"0\" w:type=\"auto\"/><w:tblLook w:val=\"04A0\"/></w:tblPr>"
        xml += "<w:tblGrid>"
        for _ in header { xml += "<w:gridCol w:w=\"2400\"/>" }
        xml += "</w:tblGrid>"
        // Header row
        xml += "<w:tr>"
        for cell in header {
            let runs = renderRuns(cell.trimmingCharacters(in: .whitespaces), base: .boldOnly,
                                  hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
            xml += "<w:tc><w:tcPr><w:tcW w:w=\"2400\" w:type=\"dxa\"/></w:tcPr><w:p>\(runs)</w:p></w:tc>"
        }
        xml += "</w:tr>"
        // Data rows
        for row in rows {
            xml += "<w:tr>"
            for cell in row {
                let runs = renderRuns(cell.trimmingCharacters(in: .whitespaces), base: .plain,
                                      hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                xml += "<w:tc><w:tcPr><w:tcW w:w=\"2400\" w:type=\"dxa\"/></w:tcPr><w:p>\(runs)</w:p></w:tc>"
            }
            xml += "</w:tr>"
        }
        xml += "</w:tbl>\n<w:p/>\n"
        return (xml, i - start)
    }

    // MARK: - Inline

    struct InlineState {
        var bold = false
        var italic = false
        var strike = false
        var code = false
        static let plain = InlineState()
        static let boldOnly = { var s = InlineState(); s.bold = true; return s }()
        static let italicOnly = { var s = InlineState(); s.italic = true; return s }()
    }

    /// Produces `<w:r>...</w:r>` (and `<w:hyperlink>...</w:hyperlink>`) sequences for a
    /// markdown inline span.
    private static func renderRuns(_ s: String, base: InlineState,
                                   hyperlinks: inout [(id: String, target: String)],
                                   hyperlinkCounter: inout Int) -> String {
        var out = ""
        let chars = Array(s)
        var i = 0
        var bold = base.bold
        var italic = base.italic
        var strike = base.strike
        var code = base.code

        // Helper to emit a run of plain text with current style flags.
        func emit(_ text: String) {
            if text.isEmpty { return }
            var rPr = ""
            if bold   { rPr += "<w:b/>" }
            if italic { rPr += "<w:i/>" }
            if strike { rPr += "<w:strike/>" }
            if code   { rPr += "<w:rFonts w:ascii=\"Menlo\" w:hAnsi=\"Menlo\" w:cs=\"Menlo\"/>" }
            let rPrTag = rPr.isEmpty ? "" : "<w:rPr>\(rPr)</w:rPr>"
            out += "<w:r>\(rPrTag)<w:t xml:space=\"preserve\">\(escapeText(text))</w:t></w:r>"
        }

        var buf = ""
        while i < chars.count {
            let c = chars[i]

            // Inline code `x`
            if c == "`" {
                if let close = findClose(chars, from: i + 1, char: "`") {
                    emit(buf); buf = ""
                    code = true
                    emit(String(chars[(i+1)..<close]))
                    code = false
                    i = close + 1; continue
                }
            }

            // Image ![alt](url) — render as italic alt-text with the URL in parens
            if c == "!", i + 1 < chars.count, chars[i+1] == "[" {
                if let parsed = parseLink(chars, from: i + 1) {
                    emit(buf); buf = ""
                    let prevItalic = italic; italic = true
                    emit("[image: \(parsed.text)]")
                    italic = prevItalic
                    if !parsed.url.isEmpty {
                        emit(" (")
                        let hid = "rIdH\(hyperlinkCounter)"; hyperlinkCounter += 1
                        hyperlinks.append((id: hid, target: parsed.url))
                        out += "<w:hyperlink r:id=\"\(hid)\"><w:r><w:rPr><w:color w:val=\"0066CC\"/><w:u w:val=\"single\"/></w:rPr><w:t xml:space=\"preserve\">\(escapeText(parsed.url))</w:t></w:r></w:hyperlink>"
                        emit(")")
                    }
                    i = parsed.end; continue
                }
            }

            // Link [text](url)
            if c == "[" {
                if let parsed = parseLink(chars, from: i) {
                    emit(buf); buf = ""
                    let hid = "rIdH\(hyperlinkCounter)"; hyperlinkCounter += 1
                    hyperlinks.append((id: hid, target: parsed.url))
                    // Render link text with current style + blue underline.
                    var rPr = ""
                    if bold   { rPr += "<w:b/>" }
                    if italic { rPr += "<w:i/>" }
                    rPr += "<w:color w:val=\"0066CC\"/><w:u w:val=\"single\"/>"
                    out += "<w:hyperlink r:id=\"\(hid)\"><w:r><w:rPr>\(rPr)</w:rPr><w:t xml:space=\"preserve\">\(escapeText(parsed.text))</w:t></w:r></w:hyperlink>"
                    i = parsed.end; continue
                }
            }

            // Strikethrough ~~x~~
            if c == "~", i + 1 < chars.count, chars[i+1] == "~" {
                if let close = findCloseStr(chars, from: i + 2, marker: "~~") {
                    emit(buf); buf = ""
                    var inner = InlineState(); inner.bold = bold; inner.italic = italic; inner.strike = true
                    out += renderRuns(String(chars[(i+2)..<close]), base: inner,
                                      hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    i = close + 2; continue
                }
            }

            // Bold ** **
            if (c == "*" || c == "_"), i + 1 < chars.count, chars[i+1] == c {
                let m = String(c) + String(c)
                if let close = findCloseStr(chars, from: i + 2, marker: m) {
                    emit(buf); buf = ""
                    var inner = InlineState(); inner.bold = true; inner.italic = italic; inner.strike = strike
                    out += renderRuns(String(chars[(i+2)..<close]), base: inner,
                                      hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    i = close + 2; continue
                }
            }

            // Italic *
            if c == "*" || c == "_" {
                if let close = findClose(chars, from: i + 1, char: c) {
                    emit(buf); buf = ""
                    var inner = InlineState(); inner.bold = bold; inner.italic = true; inner.strike = strike
                    out += renderRuns(String(chars[(i+1)..<close]), base: inner,
                                      hyperlinks: &hyperlinks, hyperlinkCounter: &hyperlinkCounter)
                    i = close + 1; continue
                }
            }

            buf.append(c)
            i += 1
        }
        emit(buf)
        return out
    }

    // MARK: - Block parsing helpers (mirror Markdown.swift)

    private static func parseHeading(_ s: String) -> (level: Int, text: String)? {
        var level = 0; var idx = s.startIndex
        while idx < s.endIndex, s[idx] == "#", level < 6 { level += 1; idx = s.index(after: idx) }
        guard level >= 1, idx < s.endIndex, s[idx] == " " else { return nil }
        return (level, String(s[s.index(after: idx)...]))
    }
    private static func isHRLine(_ s: String) -> Bool {
        let t = s.replacingOccurrences(of: " ", with: "")
        guard t.count >= 3 else { return false }
        return t.allSatisfy { $0 == "-" } || t.allSatisfy { $0 == "*" } || t.allSatisfy { $0 == "_" }
    }
    private static func isULItem(_ s: String) -> Bool { s.hasPrefix("- ") || s.hasPrefix("* ") || s.hasPrefix("+ ") }
    private static func isOLItem(_ s: String) -> Bool {
        guard let dot = s.firstIndex(of: ".") else { return false }
        let prefix = s[s.startIndex..<dot]
        guard !prefix.isEmpty, prefix.allSatisfy({ $0.isNumber }) else { return false }
        let after = s.index(after: dot)
        return after < s.endIndex && s[after] == " "
    }
    private static func isTaskItem(_ s: String) -> Bool {
        s.hasPrefix("- [ ] ") || s.hasPrefix("- [x] ") || s.hasPrefix("- [X] ")
    }
    private static func isTableDivider(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.contains("|") else { return false }
        let cells = splitTableRow(t)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { c in
            let s = c.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ":", with: "")
            return s.count >= 3 && s.allSatisfy { $0 == "-" }
        }
    }
    private static func splitTableRow(_ s: String) -> [String] {
        var t = s
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.components(separatedBy: "|")
    }
    private static func findClose(_ c: [Character], from: Int, char: Character) -> Int? {
        var i = from; while i < c.count { if c[i] == char { return i }; i += 1 }; return nil
    }
    private static func findCloseStr(_ c: [Character], from: Int, marker: String) -> Int? {
        let m = Array(marker); var i = from
        while i + m.count <= c.count { if Array(c[i..<(i + m.count)]) == m { return i }; i += 1 }; return nil
    }
    private static func parseLink(_ c: [Character], from: Int) -> (text: String, url: String, end: Int)? {
        guard from < c.count, c[from] == "[" else { return nil }
        guard let te = findClose(c, from: from + 1, char: "]") else { return nil }
        guard te + 1 < c.count, c[te + 1] == "(" else { return nil }
        guard let ue = findClose(c, from: te + 2, char: ")") else { return nil }
        return (String(c[(from+1)..<te]), String(c[(te+2)..<ue]), ue + 1)
    }

    // MARK: - XML escaping

    private static func escapeText(_ s: String) -> String {
        var r = ""
        for ch in s {
            switch ch {
            case "<": r += "&lt;"
            case ">": r += "&gt;"
            case "&": r += "&amp;"
            default: r.append(ch)
            }
        }
        return r
    }
    private static func escapeAttr(_ s: String) -> String {
        escapeText(s).replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func makeTempDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("simplemd-docx-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: - Static OOXML scaffolding

    static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
    <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
    </Types>
    """

    static let rootRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
    </Relationships>
    """

    static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>
    <w:style w:type="paragraph" w:styleId="Normal" w:default="1"><w:name w:val="Normal"/></w:style>
    <w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="360" w:after="120"/></w:pPr><w:rPr><w:b/><w:sz w:val="40"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="320" w:after="100"/></w:pPr><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading3"><w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="280" w:after="80"/></w:pPr><w:rPr><w:b/><w:sz w:val="26"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading4"><w:name w:val="heading 4"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="240" w:after="80"/></w:pPr><w:rPr><w:b/><w:sz w:val="22"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading5"><w:name w:val="heading 5"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="200" w:after="60"/></w:pPr><w:rPr><w:b/><w:i/><w:sz w:val="22"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Heading6"><w:name w:val="heading 6"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:spacing w:before="160" w:after="60"/></w:pPr><w:rPr><w:b/><w:caps/><w:sz w:val="20"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/><w:basedOn w:val="Normal"/><w:pPr><w:ind w:left="720"/></w:pPr><w:rPr><w:i/><w:color w:val="666666"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="Code"><w:name w:val="Code"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="0"/><w:shd w:val="clear" w:color="auto" w:fill="F4F4F4"/><w:ind w:left="240"/></w:pPr><w:rPr><w:rFonts w:ascii="Menlo" w:hAnsi="Menlo"/><w:sz w:val="20"/></w:rPr></w:style>
    <w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/><w:pPr><w:ind w:left="720"/></w:pPr></w:style>
    <w:style w:type="table" w:styleId="TableGrid"><w:name w:val="Table Grid"/><w:tblPr><w:tblBorders><w:top w:val="single" w:sz="4" w:color="CCCCCC"/><w:left w:val="single" w:sz="4" w:color="CCCCCC"/><w:bottom w:val="single" w:sz="4" w:color="CCCCCC"/><w:right w:val="single" w:sz="4" w:color="CCCCCC"/><w:insideH w:val="single" w:sz="4" w:color="CCCCCC"/><w:insideV w:val="single" w:sz="4" w:color="CCCCCC"/></w:tblBorders></w:tblPr></w:style>
    </w:styles>
    """

    static let numberingXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:abstractNum w:abstractNumId="0">
    <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr><w:rPr><w:rFonts w:ascii="Symbol" w:hAnsi="Symbol"/></w:rPr></w:lvl>
    </w:abstractNum>
    <w:abstractNum w:abstractNumId="1">
    <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>
    </w:abstractNum>
    <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
    <w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>
    </w:numbering>
    """
}
