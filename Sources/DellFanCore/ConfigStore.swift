import Foundation

public struct AppPaths: Sendable {
    public let supportDirectory: URL
    public let logFile: URL

    public init(supportDirectory: URL, logFile: URL) {
        self.supportDirectory = supportDirectory
        self.logFile = logFile
    }

    public var configFile: URL {
        supportDirectory.appendingPathComponent("config.ini", isDirectory: false)
    }

    /// Standard macOS locations. Environment overrides are primarily for tests
    /// and for running an isolated demo instance.
    public static func standard(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> AppPaths {
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser

        let support: URL
        if let override = environment["DFC_CONFIG_DIR"], !override.isEmpty {
            support = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            support = home.appendingPathComponent(
                "Library/Application Support/Dell Fans Controller",
                isDirectory: true
            )
        }

        let log: URL
        if let override = environment["DFC_LOG_FILE"], !override.isEmpty {
            log = URL(fileURLWithPath: override, isDirectory: false)
        } else {
            log = home.appendingPathComponent("Library/Logs/DellFansController.log", isDirectory: false)
        }

        return AppPaths(supportDirectory: support, logFile: log)
    }
}

public final class ConfigStore {
    public static let section = "ipmi"

    private let fileManager = FileManager.default
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public var fileURL: URL {
        directory.appendingPathComponent("config.ini", isDirectory: false)
    }

    public var exists: Bool {
        fileManager.fileExists(atPath: fileURL.path)
    }

    public func load() -> IPMISettings {
        guard let data = try? Data(contentsOf: fileURL) else {
            return .default
        }
        let values = INI.parse(INI.decode(data))

        func value(_ key: String, default fallback: String) -> String {
            // Match GetPrivateProfileString: the fallback applies only when the
            // key is absent, not when the stored value is empty.
            INI.value(in: values, section: Self.section, key: key) ?? fallback
        }

        let tool = INI.value(in: values, section: Self.section, key: "ipmitool")
        return IPMISettings(
            host: value("ip", default: IPMISettings.default.host),
            user: value("user", default: IPMISettings.default.user),
            password: value("password", default: IPMISettings.default.password),
            ipmitoolPath: (tool?.isEmpty ?? true) ? nil : tool
        )
    }

    /// Writes the three original keys. An optional `ipmitool=` key is read but
    /// never written, so a hand-edited tool override survives saving.
    @discardableResult
    public func save(_ settings: IPMISettings) throws -> URL {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let existing = (try? Data(contentsOf: fileURL)).map(INI.decode) ?? ""
        let updated = INI.updating(
            existing,
            section: Self.section,
            values: [
                ("ip", settings.host),
                ("user", settings.user),
                ("password", settings.password)
            ]
        )

        try Data(updated.utf8).write(to: fileURL, options: .atomic)
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        return fileURL
    }

    /// Copies a `config.ini` from an older location (for example next to the
    /// Windows executable) the first time the app starts.
    @discardableResult
    public func importLegacy(from candidates: [URL]) -> URL? {
        guard !exists else { return nil }
        for candidate in candidates {
            guard candidate.standardizedFileURL != fileURL.standardizedFileURL else { continue }
            guard fileManager.fileExists(atPath: candidate.path),
                  let data = try? Data(contentsOf: candidate) else { continue }
            do {
                try fileManager.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                try Data(INI.decode(data).utf8).write(to: fileURL, options: .atomic)
                try? fileManager.setAttributes(
                    [.posixPermissions: 0o600],
                    ofItemAtPath: fileURL.path
                )
                return candidate
            } catch {
                return nil
            }
        }
        return nil
    }
}
