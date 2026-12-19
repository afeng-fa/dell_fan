import Foundation

public enum SensorParser {
    /// The original tool filters `ipmitool sensor` output down to these four
    /// sensor categories, using a case-sensitive substring match.
    public static let keywords = ["Temp", "RPM", "Voltage", "Current"]

    /// Parses the pipe-delimited table printed by `ipmitool sensor`.
    ///
    /// The original maps the columns as follows:
    ///   0 name, 1 value, 2 unit, 3 status,
    ///   5 lower critical, 6 lower non-critical,
    ///   7 upper non-critical, 8 upper critical.
    public static func parse(_ output: String) -> [SensorReading] {
        var readings: [SensorReading] = []

        let lines = output.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
        for lineSlice in lines {
            let line = String(lineSlice)
            guard keywords.contains(where: { line.contains($0) }) else { continue }

            let parts = line.components(separatedBy: "|")
            guard parts.count >= 9 else { continue }

            let selected = [parts[0], parts[1], parts[2], parts[3], parts[5], parts[6], parts[7], parts[8]]
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard !selected[0].isEmpty else { continue }

            readings.append(
                SensorReading(
                    id: readings.count,
                    name: selected[0],
                    value: selected[1],
                    unit: selected[2],
                    status: selected[3],
                    faultMin: selected[4],
                    warnMin: selected[5],
                    warnMax: selected[6],
                    faultMax: selected[7]
                )
            )
        }

        return readings
    }
}
