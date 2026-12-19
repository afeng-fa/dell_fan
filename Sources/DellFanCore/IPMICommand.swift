import Foundation

/// An IPMI operation used by the app.
///
/// The raw byte sequences are byte-for-byte identical to the Windows tool:
///   reset to auto   : raw 0x30 0x30 0x01 0x01
///   disable auto    : raw 0x30 0x30 0x01 0x00
///   all fans        : raw 0x30 0x30 0x02 0xff 0xNN
///   fan zone 0…5    : raw 0x30 0x30 0x02 0x0N 0xNN
public enum IPMICommand: Equatable, Sendable {
    case resetToAuto
    case disableAutoMode
    case setAllFans(percent: Int)
    case setFan(zone: Int, percent: Int)
    case readSensors

    /// Only IPMI LAN (lanplus) is used, exactly like the original tool.
    /// The password is supplied through the IPMI_PASSWORD environment variable
    /// (ipmitool's -E option) so it never appears in the process argument list.
    public func arguments(credentials: IPMICredentials) throws -> [String] {
        let credentials = try credentials.validated()

        var args = [
            "-I", "lanplus",
            "-H", credentials.host,
            "-U", credentials.user,
            "-E",
            "-N", "6",
            "-R", "1"
        ]
        args.append(contentsOf: rawArguments())
        return args
    }

    /// Arguments after the connection options. Useful for tests and logging.
    public func rawArguments() -> [String] {
        switch self {
        case .resetToAuto:
            return ["raw", "0x30", "0x30", "0x01", "0x01"]
        case .disableAutoMode:
            return ["raw", "0x30", "0x30", "0x01", "0x00"]
        case .setAllFans(let percent):
            return ["raw", "0x30", "0x30", "0x02", "0xff", Self.hex(percent)]
        case .setFan(let zone, let percent):
            return ["raw", "0x30", "0x30", "0x02", Self.hex(zone), Self.hex(percent)]
        case .readSensors:
            return ["sensor"]
        }
    }

    public var timeout: TimeInterval {
        switch self {
        case .readSensors:
            return 120
        default:
            return 30
        }
    }

    public var label: String {
        switch self {
        case .resetToAuto:
            return "恢复自动模式"
        case .disableAutoMode:
            return "关闭自动模式"
        case .setAllFans(let percent):
            return "全部风扇设为 \(percent)%"
        case .setFan(let zone, let percent):
            return "风扇 \(zone + 1) 设为 \(percent)%"
        case .readSensors:
            return "读取传感器"
        }
    }

    /// Lower-case, two digit hex, matching the original `0x{3:x2}` format.
    static func hex(_ value: Int) -> String {
        String(format: "0x%02x", value)
    }
}
