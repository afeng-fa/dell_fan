import Foundation

/// High-level IPMI operations matching the Windows application, plus a few
/// convenience batching rules that produce the same final fan state.
public final class IPMIService {
    public let runner: IPMIRunning

    public init(runner: IPMIRunning) {
        self.runner = runner
    }

    public func resetToAuto(credentials: IPMICredentials) async throws {
        try await execute(.resetToAuto, credentials: credentials)
    }

    /// Disables automatic control, then sets every fan to `percent`.
    public func setAllFans(percent: Int, credentials: IPMICredentials) async throws {
        try Self.validate(percent: percent)
        try await execute(.disableAutoMode, credentials: credentials)
        try await execute(.setAllFans(percent: percent), credentials: credentials)
    }

    /// Disables automatic control, then sets a single fan zone (0-based).
    public func setFan(zone: Int, percent: Int, credentials: IPMICredentials) async throws {
        guard (0...5).contains(zone) else { throw IPMIError.invalidZone(zone) }
        try Self.validate(percent: percent)
        try await execute(.disableAutoMode, credentials: credentials)
        try await execute(.setFan(zone: zone, percent: percent), credentials: credentials)
    }

    /// Applies six per-fan speeds. The automatic mode is disabled once instead
    /// of once per fan; the resulting fan speeds are identical to six separate
    /// "Set Fan_N Speed" clicks.
    public func setPreset(_ speeds: [Int], credentials: IPMICredentials) async throws {
        guard speeds.count == SpeedState.fanCount else { throw IPMIError.invalidPreset }
        for speed in speeds {
            try Self.validate(percent: speed)
        }

        try await execute(.disableAutoMode, credentials: credentials)
        for (zone, speed) in speeds.enumerated() {
            try await execute(.setFan(zone: zone, percent: speed), credentials: credentials)
        }
    }

    /// Reads the sensor table. Partial output is accepted when ipmitool exits
    /// non-zero after printing rows (some iDRACs do this for dead sensors).
    public func fetchSensors(credentials: IPMICredentials) async throws -> [SensorReading] {
        let result = try await runner.run(.readSensors, credentials: credentials, timeout: nil)
        // The original parses stdout only; stderr is reserved for errors.
        let readings = SensorParser.parse(result.stdout)

        if result.timedOut {
            if readings.isEmpty {
                throw IPMIError.timedOut(
                    host: credentials.trimmedHost,
                    seconds: IPMICommand.readSensors.timeout
                )
            }
            return readings
        }

        if result.exitCode != 0 && readings.isEmpty {
            throw IPMIError.commandFailed(exit: result.exitCode, output: result.combinedOutput)
        }

        return readings
    }

    private func execute(_ command: IPMICommand, credentials: IPMICredentials) async throws {
        let result = try await runner.run(command, credentials: credentials, timeout: nil)
        if result.timedOut {
            throw IPMIError.timedOut(host: credentials.trimmedHost, seconds: command.timeout)
        }
        if result.exitCode != 0 {
            throw IPMIError.commandFailed(exit: result.exitCode, output: result.combinedOutput)
        }
    }

    private static func validate(percent: Int) throws {
        guard (SpeedState.minimum...SpeedState.maximum).contains(percent) else {
            throw IPMIError.invalidSpeed(percent)
        }
    }
}
