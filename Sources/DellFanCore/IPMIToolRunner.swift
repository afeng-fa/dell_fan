import Darwin
import Foundation

public struct IPMIResult: Equatable, Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let duration: TimeInterval
    public let timedOut: Bool

    public init(
        exitCode: Int32,
        stdout: String,
        stderr: String,
        duration: TimeInterval,
        timedOut: Bool
    ) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.duration = duration
        self.timedOut = timedOut
    }

    public var succeeded: Bool {
        exitCode == 0 && !timedOut
    }

    /// Combined, trimmed output. ipmitool writes errors to stderr and sensor
    /// rows to stdout; keeping both makes failures diagnosable.
    public var combinedOutput: String {
        let out = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let err = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (out.isEmpty, err.isEmpty) {
        case (false, true): return out
        case (true, false): return err
        case (false, false): return out + "\n" + err
        case (true, true): return ""
        }
    }
}

public protocol IPMIRunning: AnyObject {
    func run(
        _ command: IPMICommand,
        credentials: IPMICredentials,
        timeout: TimeInterval?
    ) async throws -> IPMIResult
}

/// Runs the bundled ipmitool, with a hard wall-clock timeout, captured output,
/// and the password passed only through the environment.
public final class IPMIToolRunner: IPMIRunning, @unchecked Sendable {
    public let executableURL: URL
    private let logger: IPMILogging?

    public init(executableURL: URL, logger: IPMILogging? = nil) {
        self.executableURL = executableURL
        self.logger = logger
    }

    public func run(
        _ command: IPMICommand,
        credentials: IPMICredentials,
        timeout: TimeInterval? = nil
    ) async throws -> IPMIResult {
        let arguments = try command.arguments(credentials: credentials)
        let effectiveTimeout = timeout ?? command.timeout
        let executable = executableURL
        let password = credentials.password
        let host = credentials.trimmedHost
        let label = command.label
        let logger = self.logger

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let result = try Self.runProcess(
                        executable: executable,
                        arguments: arguments,
                        password: password,
                        timeout: effectiveTimeout
                    )
                    Self.log(result, label: label, host: host, executable: executable, logger: logger)
                    continuation.resume(returning: result)
                } catch {
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    logger?.log("\(label) 主机=\(host) 启动失败：\(message)")
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func runProcess(
        executable: URL,
        arguments: [String],
        password: String,
        timeout: TimeInterval
    ) throws -> IPMIResult {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("dfc-ipmi-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let stdoutURL = directory.appendingPathComponent("stdout", isDirectory: false)
        let stderrURL = directory.appendingPathComponent("stderr", isDirectory: false)
        guard fileManager.createFile(atPath: stdoutURL.path, contents: nil),
              fileManager.createFile(atPath: stderrURL.path, contents: nil),
              let stdoutHandle = try? FileHandle(forWritingTo: stdoutURL),
              let stderrHandle = try? FileHandle(forWritingTo: stderrURL) else {
            throw IPMIError.launchFailed("Could not create temporary output files.")
        }
        defer {
            try? stdoutHandle.close()
            try? stderrHandle.close()
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutHandle
        process.standardError = stderrHandle

        var environment = ProcessInfo.processInfo.environment
        environment["IPMI_PASSWORD"] = password
        environment["LC_ALL"] = "C"
        environment["LANG"] = "C"
        environment["LANGUAGE"] = "C"
        process.environment = environment

        let timedOut = TimeoutFlag()
        let started = Date()
        do {
            try process.run()
        } catch {
            throw IPMIError.launchFailed("\(executable.lastPathComponent): \(error.localizedDescription)")
        }

        var timer: DispatchWorkItem?
        if timeout > 0 {
            let workItem = DispatchWorkItem {
                guard process.isRunning else { return }
                timedOut.mark()
                process.terminate()
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }
            }
            timer = workItem
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: workItem)
        }

        process.waitUntilExit()
        timer?.cancel()

        try? stdoutHandle.close()
        try? stderrHandle.close()

        let duration = Date().timeIntervalSince(started)
        let stdout = decode(try? Data(contentsOf: stdoutURL))
        let stderr = decode(try? Data(contentsOf: stderrURL))

        return IPMIResult(
            exitCode: process.terminationStatus,
            stdout: stdout,
            stderr: stderr,
            duration: duration,
            timedOut: timedOut.value
        )
    }

    private static func decode(_ data: Data?) -> String {
        guard let data, !data.isEmpty else { return "" }
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    private static func log(
        _ result: IPMIResult,
        label: String,
        host: String,
        executable: URL,
        logger: IPMILogging?
    ) {
        guard let logger else { return }
        let milliseconds = Int((result.duration * 1000).rounded())
        var line = "\(label) 主机=\(host) "
        if result.timedOut {
            line += "超时 "
        } else {
            line += "退出码=\(result.exitCode) "
        }
        line += "耗时=\(milliseconds) 毫秒 ipmitool 路径=\(executable.path)"

        if !result.succeeded {
            let output = truncate(result.combinedOutput, limit: 2000)
            if !output.isEmpty {
                line += "\n  输出：" + output.replacingOccurrences(of: "\n", with: "\n          ")
            }
        }
        logger.log(line)
    }

    private static func truncate(_ text: String, limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit)) + "…"
    }
}

private final class TimeoutFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flagged = false

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return flagged
    }

    func mark() {
        lock.lock()
        flagged = true
        lock.unlock()
    }
}
