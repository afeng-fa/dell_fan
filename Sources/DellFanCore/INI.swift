import Foundation

/// A small, case-insensitive INI reader/writer.
///
/// It preserves comments and unrelated sections when writing, and can read the
/// UTF-8 and UTF-16 files produced by Windows tools.
public enum INI {
    public static func decode(_ data: Data) -> String {
        if data.count >= 2 {
            let bytes = [UInt8](data.prefix(2))
            if bytes == [0xFF, 0xFE] || bytes == [0xFE, 0xFF] {
                if let text = String(data: data, encoding: .utf16) {
                    return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
                }
            }

            // BOM-less UTF-16: ASCII-heavy INI files contain NUL bytes.
            let probe = [UInt8](data.prefix(4))
            if probe.contains(0) {
                if let text = String(data: data, encoding: .utf16LittleEndian) {
                    return text
                }
                if let text = String(data: data, encoding: .utf16BigEndian) {
                    return text
                }
            }
        }
        if let text = String(data: data, encoding: .utf8) {
            return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        }
        if let text = String(data: data, encoding: .utf16LittleEndian) {
            return text
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// Parses everything into `[lowercased section: [lowercased key: value]]`.
    /// The first `=` separates a key from its value; `;` and `#` start comments.
    public static func parse(_ text: String) -> [String: [String: String]] {
        var result: [String: [String: String]] = [:]
        var currentSection: String?

        for rawLine in text.split(whereSeparator: { $0.isNewline }) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix(";"), !line.hasPrefix("#") else { continue }

            if line.hasPrefix("["), line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                if let section = currentSection, result[section] == nil {
                    result[section] = [:]
                }
                continue
            }

            guard let section = currentSection, let equals = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<equals]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            result[section, default: [:]][key] = value
        }

        return result
    }

    public static func value(
        in values: [String: [String: String]],
        section: String,
        key: String
    ) -> String? {
        values[section.lowercased()]?[key.lowercased()]
    }

    /// Updates or adds `values` inside `section`, leaving the rest of the file
    /// untouched.
    public static func updating(
        _ text: String,
        section: String,
        values: [(key: String, value: String)]
    ) -> String {
        var lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }

        let targetSection = section.lowercased()
        let sanitized = values.map { (key: $0.key, value: sanitize($0.value)) }

        var sectionStart: Int?
        var sectionEnd = lines.count
        for (index, line) in lines.enumerated() {
            guard let name = sectionName(line), name.lowercased() == targetSection else { continue }
            sectionStart = index
            sectionEnd = lines.count
            if index + 1 < lines.count {
                for following in (index + 1)..<lines.count where sectionName(lines[following]) != nil {
                    sectionEnd = following
                    break
                }
            }
            break
        }

        if let start = sectionStart {
            for pair in sanitized {
                var found = false
                var index = start + 1
                while index < sectionEnd {
                    let line = lines[index].trimmingCharacters(in: .whitespaces)
                    if !line.hasPrefix(";"), !line.hasPrefix("#"), let equals = line.firstIndex(of: "=") {
                        let key = line[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
                        if key == pair.key.lowercased() {
                            lines[index] = "\(pair.key)=\(pair.value)"
                            found = true
                            break
                        }
                    }
                    index += 1
                }
                if !found {
                    lines.insert("\(pair.key)=\(pair.value)", at: sectionEnd)
                    sectionEnd += 1
                }
            }
        } else {
            if let last = lines.last, !last.trimmingCharacters(in: .whitespaces).isEmpty {
                lines.append("")
            }
            lines.append("[\(section)]")
            for pair in sanitized {
                lines.append("\(pair.key)=\(pair.value)")
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func sectionName(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return nil }
        return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    private static func sanitize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
