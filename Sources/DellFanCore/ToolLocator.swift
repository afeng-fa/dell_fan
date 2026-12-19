import Foundation

public enum ToolLocator {
    /// Finds the ipmitool binary in this order:
    ///   1. DFC_IPMITOOL environment variable (tests / power users)
    ///   2. `ipmitool=` from config.ini
    ///   3. the binary bundled inside the app
    ///   4. common Homebrew / MacPorts / user locations
    ///   5. PATH
    public static func resolve(
        explicit: String?,
        bundledResourceURL: URL?,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        let fileManager = FileManager.default

        func executable(_ path: String) -> URL? {
            guard !path.isEmpty else { return nil }
            let url = URL(fileURLWithPath: path, isDirectory: false)
            return fileManager.isExecutableFile(atPath: url.path) ? url : nil
        }

        if let override = environment["DFC_IPMITOOL"], let found = executable(override) {
            return found
        }

        if let explicit, !explicit.isEmpty {
            if let found = executable(explicit) {
                return found
            }
            // A relative path is interpreted relative to the app bundle's parent.
            if !explicit.hasPrefix("/"), let resource = bundledResourceURL {
                let base = resource.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                if let found = executable(base.appendingPathComponent(explicit).path) {
                    return found
                }
            }
        }

        if let resource = bundledResourceURL {
            if let found = executable(resource.appendingPathComponent("bin/ipmitool").path) {
                return found
            }
        }

        let home = fileManager.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/ipmitool",
            "/usr/local/bin/ipmitool",
            "/opt/local/bin/ipmitool",
            "\(home)/.local/bin/ipmitool",
            "\(home)/bin/ipmitool"
        ]
        for candidate in candidates {
            if let found = executable(candidate) {
                return found
            }
        }

        let path = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        for directory in path.split(separator: ":") {
            let candidate = URL(fileURLWithPath: String(directory), isDirectory: true)
                .appendingPathComponent("ipmitool")
            if fileManager.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }

        return nil
    }
}
