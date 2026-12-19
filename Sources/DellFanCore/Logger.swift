import Foundation

public protocol IPMILogging: AnyObject, Sendable {
    func log(_ message: String)
}

/// A tiny append-only file logger. Logs are intentionally plain text so they
/// can be inspected with Console.app, `tail`, or any text editor.
public final class FileLogger: IPMILogging, @unchecked Sendable {
    private let url: URL
    private let queue = DispatchQueue(label: "com.dellfanscontroller.logger")
    private let maxBytes: UInt64 = 1_000_000

    public init(url: URL) {
        self.url = url
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        rotateIfNeeded()
    }

    public func log(_ message: String) {
        let line = Self.timestamp() + " " + message.replacingOccurrences(of: "\r\n", with: "\n")
        let data = Data((line.hasSuffix("\n") ? line : line + "\n").utf8)
        queue.async { [url, maxBytes] in
            let fileManager = FileManager.default
            if !fileManager.fileExists(atPath: url.path) {
                try? data.write(to: url)
                return
            }
            if let attributes = try? fileManager.attributesOfItem(atPath: url.path),
               let size = (attributes[.size] as? NSNumber)?.uint64Value,
               size > maxBytes {
                let rotated = url.appendingPathExtension("1")
                try? fileManager.removeItem(at: rotated)
                try? fileManager.moveItem(at: url, to: rotated)
                try? data.write(to: url)
                return
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    /// Synchronous variant used while the app is terminating.
    public func flush(_ message: String) {
        let line = Self.timestamp() + " " + message + "\n"
        let data = Data(line.utf8)
        queue.sync {
            let fileManager = FileManager.default
            try? fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if !fileManager.fileExists(atPath: url.path) {
                try? data.write(to: url)
                return
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    private func rotateIfNeeded() {
        let fileManager = FileManager.default
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value,
              size > maxBytes else { return }
        let rotated = url.appendingPathExtension("1")
        try? fileManager.removeItem(at: rotated)
        try? fileManager.moveItem(at: url, to: rotated)
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }
}
