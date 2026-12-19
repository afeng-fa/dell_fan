import AppKit
import Combine
import DellFanCore
import Foundation

// MARK: - Presentation models

struct AppErrorInfo: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let details: String
}

enum AppSheet: Identifiable {
    case error(AppErrorInfo)
    case about

    var id: String {
        switch self {
        case .error(let info): return "error-\(info.id.uuidString)"
        case .about: return "about"
        }
    }
}

struct ToastMessage: Identifiable, Equatable {
    enum Style: Equatable {
        case success
        case info
        case error
    }

    let id = UUID()
    let text: String
    let style: Style
}

// MARK: - App model

@MainActor
final class AppModel: ObservableObject {
    @Published var host: String {
        didSet { scheduleSave() }
    }
    @Published var user: String {
        didSet { scheduleSave() }
    }
    @Published var password: String {
        didSet { scheduleSave() }
    }

    @Published private(set) var speeds = SpeedState()
    @Published private(set) var sensors: [SensorReading] = []
    @Published private(set) var isFetching = false
    @Published private(set) var isApplying = false
    @Published private(set) var lastUpdated: Date?
    @Published var toast: ToastMessage?
    @Published var sheet: AppSheet?

    let paths: AppPaths
    let toolURL: URL?
    private let store: ConfigStore
    private let service: IPMIService
    private let logger: FileLogger
    private var saveTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var terminateObserver: NSObjectProtocol?
    private var isLoaded = false
    private var didReportConfigError = false

    init(paths: AppPaths? = nil) {
        let options = LaunchOptions()
        let paths = paths ?? options.appPaths
        self.paths = paths
        let store = ConfigStore(directory: paths.supportDirectory)
        self.store = store

        // Import a Windows-style config.ini placed next to the app or in the
        // current directory, but only on first launch.
        let legacyCandidates = [
            Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("config.ini"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("config.ini")
        ]
        let imported = store.importLegacy(from: legacyCandidates)
        let settings = store.load()

        self.host = settings.host
        self.user = settings.user
        self.password = settings.password

        let logger = FileLogger(url: paths.logFile)
        self.logger = logger
        let tool = ToolLocator.resolve(
            explicit: options.ipmitool ?? settings.ipmitoolPath,
            bundledResourceURL: Bundle.main.resourceURL
        )
        self.toolURL = tool
        if let tool {
            self.service = IPMIService(runner: IPMIToolRunner(executableURL: tool, logger: logger))
        } else {
            self.service = IPMIService(runner: MissingToolRunner())
        }

        isLoaded = true
        if !store.exists {
            saveNow()
        }
        logger.log(
            "启动 版本=1.0.2 配置=\(store.fileURL.path) " +
            "ipmitool=\(tool?.path ?? "未找到")"
        )
        logger.log("启动参数：\(CommandLine.arguments.joined(separator: " "))")
        if let imported {
            logger.log("已导入旧版配置：\(imported.path)")
        }

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.saveNow()
            }
        }

        if options.autoRefresh || ProcessInfo.processInfo.environment["DFC_AUTOREFRESH"] == "1" {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                self?.refreshSensors()
            }
        }

        if let demoMode = options.demoMode,
           let mode = FanMode.all.first(where: { $0.id == demoMode }) {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 900_000_000)
                self?.applyMode(mode)
            }
        }

        if options.showAbout {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                self?.openAbout()
            }
        }
    }

    deinit {
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
        }
    }

    // MARK: Fan speed editing

    func setAllSpeed(_ value: Int) {
        speeds.setAll(value)
    }

    func setFanSpeed(_ index: Int, _ value: Int) {
        speeds.setFan(index, value)
    }

    // MARK: Fan commands

    func applyAll() {
        guard !isApplying else { return }
        // Commit an in-progress numeric edit before reading the value.
        NSApp.keyWindow?.makeFirstResponder(nil)
        guard let credentials = validatedCredentials(context: "设置全部风扇转速") else { return }

        // The Windows tool pushes the all-fans value into every per-fan control
        // before sending the command.
        speeds.setAll(speeds.all)
        let percent = speeds.all
        isApplying = true

        Task {
            defer { isApplying = false }
            do {
                try await service.setAllFans(percent: percent, credentials: credentials)
                showToast("全部风扇已设为 \(percent)%", style: .success)
            } catch {
                present(error, context: "设置全部风扇转速")
            }
        }
    }

    func applyFan(_ index: Int) {
        guard !isApplying, speeds.fans.indices.contains(index) else { return }
        // Commit an in-progress numeric edit before reading the value.
        NSApp.keyWindow?.makeFirstResponder(nil)
        guard let credentials = validatedCredentials(context: "设置风扇 \(index + 1) 转速") else { return }

        let percent = speeds.fans[index]
        isApplying = true
        Task {
            defer { isApplying = false }
            do {
                try await service.setFan(zone: index, percent: percent, credentials: credentials)
                showToast("风扇 \(index + 1) 已设为 \(percent)%", style: .success)
            } catch {
                present(error, context: "设置风扇 \(index + 1) 转速")
            }
        }
    }

    func applyMode(_ mode: FanMode) {
        guard !isApplying else { return }
        speeds.setPreset(mode.speeds)
        guard let credentials = validatedCredentials(context: "应用\(mode.title)") else { return }

        let speeds = mode.speeds
        isApplying = true
        Task {
            defer { isApplying = false }
            do {
                try await service.setPreset(speeds, credentials: credentials)
                showToast("已应用\(mode.title)", style: .success)
            } catch {
                present(error, context: "应用\(mode.title)")
            }
        }
    }

    func resetToAuto() {
        guard !isApplying else { return }
        guard let credentials = validatedCredentials(context: "恢复自动风扇控制") else { return }

        isApplying = true
        Task {
            defer { isApplying = false }
            do {
                try await service.resetToAuto(credentials: credentials)
                showToast("已恢复自动风扇控制", style: .success)
            } catch {
                present(error, context: "恢复自动风扇控制")
            }
        }
    }

    // MARK: Sensors

    func refreshSensors() {
        guard !isFetching else { return }
        guard let credentials = validatedCredentials(context: "读取传感器") else { return }

        isFetching = true
        Task {
            defer { isFetching = false }
            do {
                let readings = try await service.fetchSensors(credentials: credentials)
                sensors = readings
                lastUpdated = Date()
                if readings.isEmpty {
                    showToast(
                        "iDRAC 未返回温度、风扇、电压或电流传感器。",
                        style: .info
                    )
                }
            } catch {
                present(error, context: "读取传感器")
            }
        }
    }

    // MARK: Settings persistence

    func saveNow() {
        saveTask?.cancel()
        do {
            try store.save(IPMISettings(host: host, user: user, password: password))
        } catch {
            logger.log("无法保存配置：\(error.localizedDescription)")
            if !didReportConfigError {
                didReportConfigError = true
                showToast("无法将设置保存到 \(store.fileURL.path)", style: .error)
            }
        }
    }

    private func scheduleSave() {
        guard isLoaded else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    // MARK: Helpers

    private func validatedCredentials(context: String) -> IPMICredentials? {
        do {
            return try IPMICredentials(host: host, user: user, password: password).validated()
        } catch {
            present(error, context: context)
            return nil
        }
    }

    private func showToast(_ text: String, style: ToastMessage.Style) {
        toastTask?.cancel()
        let message = ToastMessage(text: text, style: style)
        toast = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            if self?.toast?.id == message.id {
                self?.toast = nil
            }
        }
    }

    func openAbout() {
        sheet = .about
    }

    private func present(_ error: Error, context: String) {
        logger.log("错误（\(context)）：\(error.localizedDescription)")
        sheet = .error(friendlyError(error, context: context))
    }

    private func friendlyError(_ error: Error, context: String) -> AppErrorInfo {
        guard let ipmiError = error as? IPMIError else {
            return AppErrorInfo(
                title: "出现错误",
                message: "在\(context)时发生意外错误。",
                details: error.localizedDescription
            )
        }

        switch ipmiError {
        case .toolNotFound:
            return AppErrorInfo(
                title: "找不到 ipmitool",
                message: "应用内置的 ipmitool 不存在。请重新安装应用，或通过环境变量 DFC_IPMITOOL 指定可用的 ipmitool。",
                details: "预期路径：\(Bundle.main.resourceURL?.appendingPathComponent("bin/ipmitool").path ?? "应用资源目录/bin/ipmitool")"
            )

        case .launchFailed(let reason):
            return AppErrorInfo(
                title: "无法启动 ipmitool",
                message: "macOS 拒绝启动内置的 IPMI 命令行工具。请尝试重新安装应用。",
                details: reason
            )

        case .timedOut(let host, let seconds):
            return AppErrorInfo(
                title: "连接超时",
                message: "iDRAC（\(host)）在 \(Int(seconds.rounded())) 秒内没有响应（\(context)）。请检查地址、网络或 VPN，以及 iDRAC 是否已启用 IPMI 网络访问。",
                details: "主机：\(host)\n操作：\(context)"
            )

        case .commandFailed(let exit, let output):
            return commandFailureInfo(exit: exit, output: output, context: context)

        case .invalidHost(let message):
            return AppErrorInfo(
                title: "请检查 iDRAC 地址",
                message: "\(message)请在 iDRAC 区域填写 IP 地址或主机名。",
                details: "当前值：\(host)"
            )

        case .invalidUser:
            return AppErrorInfo(
                title: "请检查用户名",
                message: "请输入 iDRAC 用户名（例如 root）。",
                details: "当前值：\(user)"
            )

        case .invalidSpeed(let value):
            return AppErrorInfo(
                title: "风扇转速无效",
                message: "风扇转速 \(value)% 超出支持范围，请输入 10% 到 100% 之间的数值。",
                details: ""
            )

        case .invalidZone(let zone):
            return AppErrorInfo(
                title: "风扇分区无效",
                message: "风扇分区 \(zone) 不存在。本应用支持风扇 1 到风扇 6。",
                details: ""
            )

        case .invalidPreset:
            return AppErrorInfo(
                title: "模式无效",
                message: "所选模式没有包含六路风扇转速。",
                details: ""
            )
        }
    }

    private func commandFailureInfo(exit: Int32, output: String, context: String) -> AppErrorInfo {
        let lower = output.lowercased()

        let title: String
        let message: String
        switch true {
        case lower.contains("rakp 2 hmac is invalid"):
            title = "登录失败"
            message = "iDRAC 拒绝了用户“\(user)”的密码。请检查密码后重试。"
        case lower.contains("unauthorized name") || lower.contains("invalid user name"):
            title = "登录失败"
            message = "iDRAC 拒绝了用户名“\(user)”。请检查 iDRAC 区域中的账号名称。"
        case lower.contains("password is longer than 20"):
            title = "密码过长"
            message = "ipmitool 的 IPMI 2.0 密码最多支持 20 字节。请缩短密码，或改用其他 iDRAC 账号。"
        case lower.contains("address lookup failed") || lower.contains("name or service not known"):
            title = "找不到主机"
            message = "无法解析地址“\(host)”。请改用 iDRAC 的 IP 地址，或检查 DNS 设置。"
        case lower.contains("connection refused") || lower.contains("no route to host"):
            title = "网络不可达"
            message = "这台 Mac 无法连接到 \(host) 的 iDRAC。请检查网络、VPN、防火墙，以及 iDRAC 是否已启用 IPMI 网络访问。"
        case lower.contains("unable to establish ipmi"):
            title = "无法连接"
            message = "iDRAC（\(host)）在\(context)时没有接受 IPMI 会话。请检查地址、用户名、密码，以及是否已在“iDRAC 设置 → 网络 → IPMI”中启用 IPMI 网络访问。"
        case lower.contains("privilege"):
            title = "权限不足"
            message = "账号“\(user)”无权发送此 IPMI 命令。请使用具有管理员权限的账号。"
        default:
            title = "IPMI 命令执行失败"
            message = "在\(context)时，iDRAC 返回了错误。完整输出如下。"
        }

        let details = [
            "主机：\(host)",
            "用户：\(user)",
            "操作：\(context)",
            "ipmitool 退出码：\(exit)",
            "",
            output.isEmpty ? "（无输出）" : output
        ].joined(separator: "\n")

        return AppErrorInfo(title: title, message: message, details: details)
    }

    // MARK: External actions

    func openIDRAC() {
        let address = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            sheet = .error(AppErrorInfo(
                title: "请检查 iDRAC 地址",
                message: "请先填写 iDRAC 的 IP 地址或主机名，再打开网页控制台。",
                details: ""
            ))
            return
        }
        let hasScheme = address.lowercased().hasPrefix("http://") || address.lowercased().hasPrefix("https://")
        guard let url = URL(string: hasScheme ? address : "http://\(address)") else {
            sheet = .error(AppErrorInfo(
                title: "地址无效",
                message: "“\(address)”不是有效的网页地址。",
                details: ""
            ))
            return
        }
        NSWorkspace.shared.open(url)
    }

    func revealConfig() {
        saveNow()
        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
    }

    func revealLog() {
        NSWorkspace.shared.activateFileViewerSelecting([paths.logFile])
    }

    func openProject() {
        if let url = URL(string: "https://github.com/zzccchen/DellEmcFansController") {
            NSWorkspace.shared.open(url)
        }
    }

    func openGuide() {
        if let url = URL(string: "https://zhuanlan.zhihu.com/p/157796567") {
            NSWorkspace.shared.open(url)
        }
    }

    var toolDescription: String {
        toolURL?.path ?? "未找到"
    }
}

private final class MissingToolRunner: IPMIRunning {
    func run(
        _ command: IPMICommand,
        credentials: IPMICredentials,
        timeout: TimeInterval?
    ) async throws -> IPMIResult {
        throw IPMIError.toolNotFound
    }
}
