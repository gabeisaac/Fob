import Foundation

public enum InputError: Error, Equatable, CustomStringConvertible {
    case host
    case sshUser
    case name
    case command
    case port
    case connectTimeout
    case commandTimeout
    case sshKeyPath
    case publicKey

    public var description: String {
        switch self {
        case .host:
            return "Enter the machine's host name."
        case .sshUser:
            return "Enter the SSH user."
        case .name:
            return "Enter a name."
        case .command:
            return "Enter the command to run."
        case .port:
            return "Port must be between 1 and 65535."
        case .connectTimeout:
            return "Connect timeout must be between 3 and 60 seconds."
        case .commandTimeout:
            return "Wait between 3 and 120 seconds."
        case .sshKeyPath:
            return "SSH key path must be an absolute path."
        case .publicKey:
            return "The SSH public key is not in a form Fob can install."
        }
    }
}

public enum Validation {
    public static let maximumNameLength = 64
    public static let maximumCommandLength = 2000

    public static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func isValidHost(_ value: String) -> Bool {
        let host = trimmed(value)
        guard !host.isEmpty, host.count <= 253 else { return false }
        if isValidIPv4(host) { return true }
        return wholeMatch(hostnameRegex, host)
    }

    public static func isValidUser(_ value: String) -> Bool {
        wholeMatch(userRegex, trimmed(value))
    }

    public static func isValidName(_ value: String) -> Bool {
        nameMessage(value) == nil
    }

    public static func isValidCommand(_ value: String) -> Bool {
        commandMessage(value) == nil
    }

    public static func isValidKeyPath(_ value: String) -> Bool {
        if value.isEmpty { return true }
        guard value.hasPrefix("/"), value.count > 1, !value.hasSuffix("/") else { return false }
        return !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || $0 == "\\" }
    }

    public static func hostMessage(_ value: String) -> String? {
        isValidHost(value) ? nil : InputError.host.description
    }

    public static func userMessage(_ value: String) -> String? {
        isValidUser(value) ? nil : InputError.sshUser.description
    }

    public static func nameMessage(_ value: String) -> String? {
        let name = trimmed(value)
        if name.isEmpty { return InputError.name.description }
        if name.count > maximumNameLength { return "Name must be \(maximumNameLength) characters or fewer." }
        if name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return "Name cannot contain control characters."
        }
        return nil
    }

    public static func commandMessage(_ value: String) -> String? {
        let command = trimmed(value)
        if command.isEmpty { return InputError.command.description }
        if command.count > maximumCommandLength { return "Command must be \(maximumCommandLength) characters or fewer." }
        if command.unicodeScalars.contains(where: { $0.value == 0 }) {
            return "Command cannot contain a null character."
        }
        return nil
    }

    public static func portMessage(_ port: Int) -> String? {
        (1...65535).contains(port) ? nil : InputError.port.description
    }

    public static func connectTimeoutMessage(_ seconds: Int) -> String? {
        (3...60).contains(seconds) ? nil : InputError.connectTimeout.description
    }

    public static func commandTimeoutMessage(_ seconds: Int) -> String? {
        (3...120).contains(seconds) ? nil : InputError.commandTimeout.description
    }

    public static func machineMessage(_ machine: Machine) -> String? {
        if let message = nameMessage(machine.name) { return message }
        if let message = hostMessage(machine.host) { return message }
        if let message = userMessage(machine.user) { return message }
        if let message = portMessage(machine.port) { return message }
        if let message = connectTimeoutMessage(machine.connectTimeoutSeconds) { return message }
        return nil
    }

    public static func buttonMessage(_ button: CommandButton) -> String? {
        if let message = nameMessage(button.title) { return message }
        if let message = commandMessage(button.command) { return message }
        if let message = commandTimeoutMessage(button.timeoutSeconds) { return message }
        return nil
    }

    private static func isValidIPv4(_ value: String) -> Bool {
        wholeMatch(ipv4Regex, value)
    }

    private static func wholeMatch(_ regex: NSRegularExpression, _ value: String) -> Bool {
        let range = NSRange(value.startIndex..., in: value)
        guard let match = regex.firstMatch(in: value, options: [], range: range) else { return false }
        return match.range == range
    }

    private static let ipv4Regex = compile(
        #"^(?:(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9][0-9]|[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9][0-9]|[0-9])$"#
    )
    private static let hostnameRegex = compile(
        #"^(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"#
    )
    private static let userRegex = compile(#"^[A-Za-z_][A-Za-z0-9._-]{0,31}$"#)

    private static func compile(_ pattern: String) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            preconditionFailure("Invalid validation pattern \(pattern): \(error)")
        }
    }
}
