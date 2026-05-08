// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import AppKit
import Foundation

func arg(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func readInputArg() -> String {
    if let s = arg("--in") { return s.replacingOccurrences(of: "\\n", with: "\n") }
    if let p = arg("--input") {
        return (try? String(contentsOfFile: p, encoding: .utf8)) ?? ""
    }
    return ""
}

let args = CommandLine.arguments

if args.count >= 2 {
    let cmd = args[1]
    switch cmd {
    case "--render":
        // Form: --render <file> --out <out>   (or --in "...", --out -)
        let outPath = arg("--out") ?? "-"
        let input: String
        if args.count >= 3, !args[2].hasPrefix("-") {
            input = (try? String(contentsOfFile: args[2], encoding: .utf8)) ?? ""
        } else {
            input = readInputArg()
        }
        exit(SelfTest.render(input: input, outPath: outPath))

    case "--render-clipboard":
        let outPath = arg("--out") ?? "-"
        exit(SelfTest.renderClipboard(outPath: outPath))

    case "--apply-format":
        guard let name = arg("--apply-format") ?? (args.count >= 3 ? args[2] : nil) else {
            FileHandle.standardError.write("missing format name\n".data(using: .utf8)!); exit(2)
        }
        let input = readInputArg()
        let range = arg("--range") ?? "0-0"
        let outPath = arg("--out") ?? "-"
        // The first arg after --apply-format may be the format name without --apply-format
        let fmtName: String = (args.count >= 3 && !args[2].hasPrefix("-")) ? args[2] : name
        exit(SelfTest.applyFormatCLI(name: fmtName, input: input, range: range, outPath: outPath))

    case "--selftest-statusitem":
        exit(SelfTest.selftestStatusItem())

    case "--selftest-window":
        exit(SelfTest.selftestWindow())

    case "--selftest-menu":
        exit(SelfTest.selftestMenu())

    case "--selftest-find":
        exit(SelfTest.selftestFindMenu())

    case "--selftest-contextmenu":
        exit(SelfTest.selftestContextMenu())

    case "--export-docx":
        guard let inP = arg("--input"), let outP = arg("--out") else {
            FileHandle.standardError.write("--export-docx needs --input <md> --out <docx>\n".data(using: .utf8)!); exit(2)
        }
        do {
            let md = try String(contentsOfFile: inP, encoding: .utf8)
            try DocxWriter.write(markdown: md, to: URL(fileURLWithPath: outP))
            exit(0)
        } catch {
            FileHandle.standardError.write("docx export failed: \(error)\n".data(using: .utf8)!)
            exit(1)
        }

    case "--selftest-save":
        guard let inP = arg("--input"), let outP = arg("--out") else {
            FileHandle.standardError.write("--selftest-save needs --input and --out\n".data(using: .utf8)!); exit(2)
        }
        let appendStr = arg("--append") ?? ""
        exit(SelfTest.selftestSave(inputPath: inP, append: appendStr, outPath: outP))

    case "--version":
        print("SimpleMD 1.0.0"); exit(0)

    default:
        // Unknown flag — fall through to GUI
        break
    }
}

// GUI mode
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
