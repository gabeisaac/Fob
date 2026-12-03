import Foundation

public enum ResultReading {
    public static let sentAndClosed = "Sent. The machine closed the connection, which is normal for a restart."
    public static let sudoNeedsARule = "This command needs a passwordless sudo rule. The password was not sent."
    public static let done = "Done."

    public static func message(command: String, result: SSHResult) -> (succeeded: Bool, message: String) {
        let combined = (result.stderr + "\n" + result.stdout).lowercased()
        if combined.contains("a password is required") || combined.contains("no tty present") {
            return (false, sudoNeedsARule)
        }
        if isRestart(command), connectionClosed(result, combined: combined) {
            return (true, sentAndClosed)
        }
        if result.exitCode == 0 {
            let output = clip(result.stdout)
            if let line = headline(command: command, output: result.stdout) {
                if output.isEmpty { return (true, line) }
                return (true, line + "\n\n" + output)
            }
            return (true, output.isEmpty ? done : output)
        }
        let explained = SSHFailureFormatting.message(for: result)
        if explained != "The command failed (\(result.exitCode))." {
            return (false, explained)
        }
        let detail = clip(result.stderr.isEmpty ? result.stdout : result.stderr)
        if detail.isEmpty {
            return (false, "The command failed (\(result.exitCode)).")
        }
        return (false, detail)
    }

    private static func isRestart(_ command: String) -> Bool {
        let lowered = command.lowercased()
        let words = lowered.split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(String.init)
        return words.contains("reboot") || words.contains("poweroff") || words.contains("shutdown")
    }

    private static func connectionClosed(_ result: SSHResult, combined: String) -> Bool {
        if result.exitCode == 0 { return false }
        return result.exitCode == 255
            || combined.contains("closed by remote host")
            || combined.contains("connection reset")
            || combined.contains("broken pipe")
            || combined.contains("connection closed")
    }

    private static func headline(command: String, output: String) -> String? {
        let word = command.split(whereSeparator: \.isWhitespace).first.map { String($0).lowercased() } ?? ""
        switch word {
        case "df":
            return diskLine(output)
        case "uptime":
            return uptimeLine(output)
        case "who":
            return whoLine(output)
        default:
            return nil
        }
    }

    private static func diskLine(_ output: String) -> String? {
        let rows = output.split(whereSeparator: \.isNewline).map { line in
            line.split(whereSeparator: \.isWhitespace).map(String.init)
        }
        let data = rows.filter { $0.count >= 6 && $0[0] != "Filesystem" }
        guard let chosen = data.first(where: { $0.last == "/" }) ?? data.first else { return nil }
        let avail = chosen[3]
        let pretty = prettySize(avail)
        guard pretty != avail || avail.last?.isLetter == true else { return nil }
        return "\(pretty) free"
    }

    private static func prettySize(_ token: String) -> String {
        let value = token.trimmingCharacters(in: .whitespaces)
        guard let suffix = value.last, value.count > 1 else { return value }
        let number = String(value.dropLast())
        let unit: String
        switch suffix {
        case "K": unit = "KB"
        case "M": unit = "MB"
        case "G": unit = "GB"
        case "T": unit = "TB"
        default: return value
        }
        return "\(number) \(unit)"
    }

    private static func uptimeLine(_ output: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"up\s+([^,\n]+)"#) else { return nil }
        let range = NSRange(output.startIndex..., in: output)
        guard let match = regex.firstMatch(in: output, range: range),
              let pieceRange = Range(match.range(at: 1), in: output) else { return nil }
        let piece = output[pieceRange].trimmingCharacters(in: .whitespaces)
        guard !piece.isEmpty else { return nil }
        if let day = piece.range(of: #"\d+\s+days?"#, options: .regularExpression) {
            return "Up \(piece[day])"
        }
        if let clock = piece.range(of: #"\d+:\d+"#, options: .regularExpression) {
            let hours = piece[clock].split(separator: ":").first.map(String.init) ?? ""
            if hours == "1" { return "Up 1 hour" }
            if !hours.isEmpty { return "Up \(hours) hours" }
        }
        return "Up \(piece)"
    }

    private static func whoLine(_ output: String) -> String {
        let names = output.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let name = line.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            return name.isEmpty ? nil : name
        }
        let count = Set(names).count
        if count == 0 { return "Nobody is logged in" }
        if count == 1 { return "1 person logged in" }
        return "\(count) people logged in"
    }

    private static let maximumLength = 100_000

    private static func clip(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= maximumLength { return trimmed }
        return String(trimmed.prefix(maximumLength)) + "\n… The rest of the output was left out."
    }
}
