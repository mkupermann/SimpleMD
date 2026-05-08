// Copyright 2026 Michael Kupermann
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// File-backed logger for diagnostics. Bypasses os_log's <private> redaction.
enum SMLogger {
    static let logURL: URL = {
        let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Logs/SimpleMD", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("simplemd.log")
    }()

    static let shared: FileHandle? = {
        let url = logURL
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let h = try? FileHandle(forWritingTo: url)
        h?.seekToEndOfFile()
        return h
    }()

    static func write(_ message: String, file: String = #file, line: Int = #line) {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let line = "\(f.string(from: Date())) \(message)\n"
        if let h = shared, let data = line.data(using: .utf8) {
            try? h.write(contentsOf: data)
        }
        // Also print to stderr in case process is foreground
        FileHandle.standardError.write(line.data(using: .utf8) ?? Data())
    }
}

func SMLog(_ message: String) {
    SMLogger.write(message)
}
