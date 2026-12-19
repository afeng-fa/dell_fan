import DellFanCore
import Foundation

/// Optional command-line switches. They are intended for development, demos,
/// and automated visual checks; normal users never need them.
struct LaunchOptions {
    let configDirectory: String?
    let logFile: String?
    let ipmitool: String?
    let autoRefresh: Bool
    let snapshotPath: String?
    let appearance: String?
    let demoMode: String?
    let showAbout: Bool

    init(arguments: [String] = CommandLine.arguments) {
        var configDirectory: String?
        var logFile: String?
        var ipmitool: String?
        var autoRefresh = false
        var snapshotPath: String?
        var appearance: String?
        var demoMode: String?
        var showAbout = false

        var index = 1
        while index < arguments.count {
            switch arguments[index] {
            case "--config-dir" where index + 1 < arguments.count:
                configDirectory = arguments[index + 1]
                index += 2
                continue
            case "--log-file" where index + 1 < arguments.count:
                logFile = arguments[index + 1]
                index += 2
                continue
            case "--ipmitool" where index + 1 < arguments.count:
                ipmitool = arguments[index + 1]
                index += 2
                continue
            case "--snapshot" where index + 1 < arguments.count:
                snapshotPath = arguments[index + 1]
                index += 2
                continue
            case "--appearance" where index + 1 < arguments.count:
                appearance = arguments[index + 1]
                index += 2
                continue
            case "--demo-mode" where index + 1 < arguments.count:
                demoMode = arguments[index + 1]
                index += 2
                continue
            case "--show-about":
                showAbout = true
            case "--autorefresh":
                autoRefresh = true
            default:
                break
            }
            index += 1
        }

        self.configDirectory = configDirectory
        self.logFile = logFile
        self.ipmitool = ipmitool
        self.autoRefresh = autoRefresh
        self.snapshotPath = snapshotPath
        self.appearance = appearance
        self.demoMode = demoMode
        self.showAbout = showAbout
    }

    var appPaths: AppPaths {
        var environment = ProcessInfo.processInfo.environment
        if let configDirectory {
            environment["DFC_CONFIG_DIR"] = configDirectory
        }
        if let logFile {
            environment["DFC_LOG_FILE"] = logFile
        }
        return AppPaths.standard(environment: environment)
    }
}
