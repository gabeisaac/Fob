import Foundation

public struct SSHCommand: Equatable, Sendable {
    public var launchPath: String
    public var arguments: [String]

    public init(launchPath: String = "/usr/bin/ssh", arguments: [String]) {
        self.launchPath = launchPath
        self.arguments = arguments
    }

    public var remoteCommand: String {
        arguments.last ?? ""
    }
}

public struct SSHResult: Equatable, Sendable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

public protocol SSHExecuting: Sendable {
    func run(_ command: SSHCommand) async throws -> SSHResult
    /// `password` is used only for this process, through SSH_ASKPASS. It is not an argument.
    func run(_ command: SSHCommand, password: String) async throws -> SSHResult
    func run(_ command: SSHCommand, timeout: TimeInterval) async throws -> SSHResult
}

public enum SSHFailureFormatting {
    public static let unreachable = "Machine unreachable"
    public static let permissionDenied = "SSH permission denied"
    public static let connectionRefused = "SSH connection refused"
    public static let couldNotResolve = "Could not resolve the machine"
    public static let unknownHostKey = "Fob has not trusted this machine yet."
    public static let hostKeyChanged = "This machine's identity changed. Trust it again only if you expected that."
    public static let timedOut = "The command timed out."

    public static func message(for result: SSHResult) -> String {
        let combined = (result.stderr + "\n" + result.stdout).lowercased()
        if combined.contains("remote host identification has changed")
            || (combined.contains("host key") && combined.contains("has changed")) {
            return hostKeyChanged
        }
        if combined.contains("host key verification failed")
            || combined.contains("host key is not known")
            || combined.contains("no matching host key") {
            return unknownHostKey
        }
        if combined.contains("permission denied") {
            return permissionDenied
        }
        if combined.contains("connection refused") {
            return connectionRefused
        }
        if combined.contains("could not resolve")
            || combined.contains("nodename nor servname")
            || combined.contains("name or service not known") {
            return couldNotResolve
        }
        if combined.contains("timed out") || combined.contains("operation timed out") || combined.contains("no route to host") {
            return unreachable
        }
        if result.exitCode == 124 || combined.contains("the command timed out") {
            return timedOut
        }
        return "The command failed (\(result.exitCode))."
    }
}

public enum CommandBuilder {
    public static let sshPath = "/usr/bin/ssh"

    public static func run(machine: Machine, keyPath: String, remote: String) throws -> SSHCommand {
        let command = Validation.trimmed(remote)
        guard Validation.isValidCommand(command) else { throw InputError.command }
        return try keyed(machine, keyPath: keyPath, remote: command)
    }

    public static func echo(machine: Machine, keyPath: String) throws -> SSHCommand {
        try keyed(machine, keyPath: keyPath, remote: "echo ok")
    }

    public static func echoTrustingNewHost(machine: Machine, keyPath: String) throws -> SSHCommand {
        try keyed(machine, keyPath: keyPath, remote: "echo ok", extraOptions: ["StrictHostKeyChecking=accept-new"])
    }

    public static func forgetKnownHost(machine: Machine) throws -> SSHCommand {
        let host = Validation.trimmed(machine.host)
        guard Validation.isValidHost(host) else { throw InputError.host }
        let port = (1...65535).contains(machine.port) ? machine.port : 22
        let target = port == 22 ? host : "[\(host)]:\(port)"
        return SSHCommand(launchPath: "/usr/bin/ssh-keygen", arguments: ["-R", target])
    }

    /// One password login that appends a validated public key. The password is not part of this command.
    public static func installAuthorizedKey(machine: Machine, publicKeyLine: String) throws -> SSHCommand {
        guard KeyMaterial.isInstallablePublicKey(publicKeyLine) else { throw InputError.publicKey }
        let host = Validation.trimmed(machine.host)
        let user = Validation.trimmed(machine.user)
        guard Validation.isValidHost(host) else { throw InputError.host }
        guard Validation.isValidUser(user) else { throw InputError.sshUser }
        var arguments = [
            "-o", "BatchMode=no",
            "-o", "ConnectTimeout=\(connectTimeout(machine))",
            "-o", "StrictHostKeyChecking=accept-new",
            "-o", "PreferredAuthentications=keyboard-interactive,password",
            "-o", "PubkeyAuthentication=no",
            "-o", "NumberOfPasswordPrompts=1"
        ]
        arguments.append(contentsOf: portArguments(machine))
        arguments.append("\(user)@\(host)")
        arguments.append(KeyMaterial.authorizedKeysCommand(publicKeyLine: publicKeyLine))
        return SSHCommand(launchPath: sshPath, arguments: arguments)
    }

    /// Logs in with the existing key and removes only that public key from the machine.
    public static func revokeAuthorizedKey(machine: Machine, keyPath: String, publicKeyLine: String) throws -> SSHCommand {
        guard KeyMaterial.isInstallablePublicKey(publicKeyLine) else { throw InputError.publicKey }
        return try keyed(
            machine,
            keyPath: keyPath,
            remote: KeyMaterial.revokeAuthorizedKeyCommand(publicKeyLine: publicKeyLine)
        )
    }

    private static func keyed(
        _ machine: Machine,
        keyPath: String,
        remote: String,
        extraOptions: [String] = []
    ) throws -> SSHCommand {
        let host = Validation.trimmed(machine.host)
        let user = Validation.trimmed(machine.user)
        guard Validation.isValidHost(host) else { throw InputError.host }
        guard Validation.isValidUser(user) else { throw InputError.sshUser }
        let key = Validation.trimmed(keyPath)
        guard Validation.isValidKeyPath(key), !key.isEmpty else { throw InputError.sshKeyPath }

        var arguments = [
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=\(connectTimeout(machine))",
            "-o", "IdentitiesOnly=yes",
            "-i", key
        ]
        for option in extraOptions {
            arguments.append("-o")
            arguments.append(option)
        }
        arguments.append(contentsOf: portArguments(machine))
        arguments.append("\(user)@\(host)")
        arguments.append(remote)
        return SSHCommand(launchPath: sshPath, arguments: arguments)
    }

    private static func connectTimeout(_ machine: Machine) -> Int {
        (3...60).contains(machine.connectTimeoutSeconds) ? machine.connectTimeoutSeconds : 8
    }

    private static func portArguments(_ machine: Machine) -> [String] {
        let port = (1...65535).contains(machine.port) ? machine.port : 22
        guard port != 22 else { return [] }
        return ["-p", String(port)]
    }
}

#if os(macOS)
public final class ProcessSSHService: SSHExecuting, @unchecked Sendable {
    public init() {}

    public func run(_ command: SSHCommand) async throws -> SSHResult {
        try await execute(command, password: nil, timeout: nil)
    }

    public func run(_ command: SSHCommand, password: String) async throws -> SSHResult {
        try await execute(command, password: password, timeout: nil)
    }

    public func run(_ command: SSHCommand, timeout: TimeInterval) async throws -> SSHResult {
        try await execute(command, password: nil, timeout: timeout)
    }

    private func execute(_ command: SSHCommand, password: String?, timeout: TimeInterval?) async throws -> SSHResult {
        let askPass = try password.map(AskPassFiles.init)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.launchPath)
        process.arguments = command.arguments
        process.standardInput = FileHandle.nullDevice
        process.qualityOfService = .userInitiated
        askPass?.apply(to: process)

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        let watch = TimeoutWatch()
        try process.run()
        if let timeout {
            watch.arm(process, after: timeout)
        }

        return await withTaskCancellationHandler { [askPass] in
            withExtendedLifetime(askPass) {}
            return await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let group = DispatchGroup()
                    var outputData = Data()
                    var errorData = Data()
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    process.waitUntilExit()
                    group.wait()
                    watch.cancel()
                    var stderr = String(decoding: errorData, as: UTF8.self)
                    var code = process.terminationStatus
                    if watch.didFire {
                        code = 124
                        stderr += "\nThe command timed out.\n"
                    }
                    continuation.resume(returning: SSHResult(
                        exitCode: code,
                        stdout: String(decoding: outputData, as: UTF8.self),
                        stderr: stderr
                    ))
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}

private final class TimeoutWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var item: DispatchWorkItem?
    private var fired = false

    func arm(_ process: Process, after seconds: TimeInterval) {
        let item = DispatchWorkItem { [weak self] in
            self?.markFired()
            if process.isRunning { process.terminate() }
        }
        lock.lock()
        self.item = item
        lock.unlock()
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + seconds, execute: item)
    }

    func cancel() {
        lock.lock()
        let item = item
        lock.unlock()
        item?.cancel()
    }

    private func markFired() {
        lock.lock()
        fired = true
        lock.unlock()
    }

    var didFire: Bool {
        lock.lock()
        defer { lock.unlock() }
        return fired
    }
}

private final class AskPassFiles {
    private let directory: URL
    private let program: URL

    init(password: String) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Fob-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let secret = directory.appendingPathComponent("secret")
        program = directory.appendingPathComponent("askpass")
        do {
            try Data((password + "\n").utf8).write(to: secret, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: secret.path)
            let script = "#!/bin/sh\n/bin/cat '\(secret.path)'\n"
            try Data(script.utf8).write(to: program, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    func apply(to process: Process) {
        var environment = ProcessInfo.processInfo.environment
        environment["SSH_ASKPASS"] = program.path
        environment["SSH_ASKPASS_REQUIRE"] = "force"
        if environment["DISPLAY"] == nil {
            environment["DISPLAY"] = "1"
        }
        process.environment = environment
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}
#endif
