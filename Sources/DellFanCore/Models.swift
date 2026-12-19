import Foundation

// MARK: - Credentials

/// Credentials used to reach the iDRAC over IPMI.
public struct IPMICredentials: Equatable, Sendable {
    public var host: String
    public var user: String
    public var password: String

    public init(host: String, user: String, password: String) {
        self.host = host
        self.user = user
        self.password = password
    }

    public var trimmedHost: String {
        host.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var trimmedUser: String {
        user.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns credentials with surrounding whitespace removed from the host and
    /// user fields, after checking the values are usable by ipmitool.
    public func validated() throws -> IPMICredentials {
        let host = trimmedHost
        guard !host.isEmpty else { throw IPMIError.invalidHost("iDRAC 地址为空。") }
        guard !host.contains(where: { $0.isWhitespace }) else {
            throw IPMIError.invalidHost("iDRAC 地址不能包含空格。")
        }

        let user = trimmedUser
        guard !user.isEmpty else { throw IPMIError.invalidUser }

        return IPMICredentials(host: host, user: user, password: password)
    }
}

// MARK: - Persisted settings

public struct IPMISettings: Equatable, Sendable {
    public var host: String
    public var user: String
    public var password: String
    /// Optional user-supplied path to an ipmitool binary. The bundled tool is
    /// used when this is nil. This is an extension over the Windows original.
    public var ipmitoolPath: String?

    public init(host: String, user: String, password: String, ipmitoolPath: String? = nil) {
        self.host = host
        self.user = user
        self.password = password
        self.ipmitoolPath = ipmitoolPath
    }

    /// The defaults used by the Windows original.
    public static let `default` = IPMISettings(
        host: "192.168.1.100",
        user: "root",
        password: "calvin"
    )
}

// MARK: - Fan speed state

/// The synchronized state of the "All Fans" control and the six per-fan
/// controls. Mirrors the original NumericUpDown/TrackBar event wiring:
///  - changing the all-fans control changes every per-fan control
///  - changing one per-fan control changes only that fan
///  - applying a mode preset changes the per-fan controls but not the all-fans
///    control.
public struct SpeedState: Equatable, Sendable {
    public static let minimum = 10
    public static let maximum = 100
    public static let step = 5
    public static let fanCount = 6

    public private(set) var all: Int
    public private(set) var fans: [Int]

    public init(all: Int = 20) {
        let value = Self.clamp(all)
        self.all = value
        self.fans = Array(repeating: value, count: Self.fanCount)
    }

    public mutating func setAll(_ value: Int) {
        let clamped = Self.clamp(value)
        all = clamped
        fans = Array(repeating: clamped, count: Self.fanCount)
    }

    public mutating func setFan(_ index: Int, _ value: Int) {
        guard fans.indices.contains(index) else { return }
        fans[index] = Self.clamp(value)
    }

    public mutating func setPreset(_ speeds: [Int]) {
        guard speeds.count == Self.fanCount else { return }
        fans = speeds.map(Self.clamp)
    }

    public static func clamp(_ value: Int) -> Int {
        min(max(value, minimum), maximum)
    }
}

// MARK: - Presets

public struct FanMode: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let speeds: [Int]

    public init(id: String, title: String, speeds: [Int]) {
        self.id = id
        self.title = title
        self.speeds = speeds
    }

    /// The same presets, in the same order, as the Windows tool.
    public static let all: [FanMode] = [
        FanMode(id: "silent", title: "静音模式", speeds: [15, 15, 15, 15, 15, 15]),
        FanMode(id: "oneNodeL", title: "单节点模式（左）", speeds: [25, 40, 30, 25, 20, 20]),
        FanMode(id: "oneNodeR", title: "单节点模式（右）", speeds: [20, 20, 25, 30, 40, 25]),
        FanMode(id: "twoNodeEco", title: "双节点模式（节能）", speeds: [15, 23, 20, 20, 23, 15]),
        FanMode(id: "twoNode125", title: "双节点模式（125W）", speeds: [25, 40, 30, 30, 40, 25])
    ]
}

// MARK: - Sensors

public struct SensorReading: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let value: String
    public let unit: String
    public let status: String
    public let faultMin: String
    public let warnMin: String
    public let warnMax: String
    public let faultMax: String

    public init(
        id: Int,
        name: String,
        value: String,
        unit: String,
        status: String,
        faultMin: String,
        warnMin: String,
        warnMax: String,
        faultMax: String
    ) {
        self.id = id
        self.name = name
        self.value = value
        self.unit = unit
        self.status = status
        self.faultMin = faultMin
        self.warnMin = warnMin
        self.warnMax = warnMax
        self.faultMax = faultMax
    }

    /// The eight values shown in the table, in column order.
    public var columns: [String] {
        [name, value, unit, status, faultMin, warnMin, warnMax, faultMax]
    }
}

// MARK: - Errors

public enum IPMIError: Error, Equatable, LocalizedError {
    case toolNotFound
    case launchFailed(String)
    case timedOut(host: String, seconds: TimeInterval)
    case invalidHost(String)
    case invalidUser
    case invalidSpeed(Int)
    case invalidZone(Int)
    case invalidPreset
    case commandFailed(exit: Int32, output: String)

    public var errorDescription: String? {
        switch self {
        case .toolNotFound:
            return "找不到 ipmitool。"
        case .launchFailed(let reason):
            return "无法启动 ipmitool：\(reason)"
        case .timedOut(let host, let seconds):
            return "\(host) 在 \(Int(seconds.rounded())) 秒内没有响应。"
        case .invalidHost(let message):
            return message
        case .invalidUser:
            return "用户名为空。"
        case .invalidSpeed(let value):
            return "风扇转速 \(value)% 超出支持范围（10%–100%）。"
        case .invalidZone(let zone):
            return "风扇分区 \(zone) 无效；有效范围为 0–5。"
        case .invalidPreset:
            return "模式预设必须包含六路风扇转速。"
        case .commandFailed(let exit, let output):
            if output.isEmpty {
                return "ipmitool 退出码为 \(exit)。"
            }
            return "ipmitool 退出码为 \(exit)：\(output)"
        }
    }
}
