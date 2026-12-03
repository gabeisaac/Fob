import Foundation

public struct ActionReport: Equatable, Sendable {
    public var succeeded: Bool
    public var message: String
    public var sshKeyPath: String?

    public init(succeeded: Bool, message: String, sshKeyPath: String? = nil) {
        self.succeeded = succeeded
        self.message = message
        self.sshKeyPath = sshKeyPath
    }
}

public enum FobCopy {
    public static let couldNotRunSSH = "Could not run ssh"
    public static let paired = "Paired. The password was not saved."
    public static let rejectedPassword = "The machine rejected that password."
    public static let enterPassword = "Enter the SSH password."
    public static let passwordLineBreak = "The password cannot contain a line break."
    public static let connected = "Connected."
}

public final class FobEngine: @unchecked Sendable {
    private let ssh: any SSHExecuting

    public init(ssh: any SSHExecuting) {
        self.ssh = ssh
    }

    public func pair(
        machine: Machine,
        publicKeyLine: String,
        privateKeyPath: String,
        password: String
    ) async -> ActionReport {
        if password.isEmpty {
            return ActionReport(succeeded: false, message: FobCopy.enterPassword)
        }
        if password.contains(where: \.isNewline) {
            return ActionReport(succeeded: false, message: FobCopy.passwordLineBreak)
        }
        if let message = Validation.machineMessage(machine) {
            return ActionReport(succeeded: false, message: message)
        }
        guard Validation.isValidKeyPath(privateKeyPath), !privateKeyPath.isEmpty else {
            return ActionReport(succeeded: false, message: InputError.sshKeyPath.description)
        }

        let install: SSHResult
        do {
            let command = try CommandBuilder.installAuthorizedKey(machine: machine, publicKeyLine: publicKeyLine)
            install = try await ssh.run(command, password: password)
        } catch let error as InputError {
            return ActionReport(succeeded: false, message: error.description)
        } catch {
            return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
        }
        guard install.exitCode == 0 else {
            let message = SSHFailureFormatting.message(for: install)
            if message == SSHFailureFormatting.permissionDenied {
                return ActionReport(succeeded: false, message: FobCopy.rejectedPassword)
            }
            return ActionReport(succeeded: false, message: message)
        }

        let check = await test(machine: machine, keyPath: privateKeyPath)
        if check.succeeded {
            return ActionReport(succeeded: true, message: FobCopy.paired, sshKeyPath: privateKeyPath)
        }
        return ActionReport(succeeded: false, message: check.message, sshKeyPath: privateKeyPath)
    }

    public func test(machine: Machine, keyPath: String) async -> ActionReport {
        if let message = Validation.machineMessage(machine) {
            return ActionReport(succeeded: false, message: message)
        }
        do {
            let command = try CommandBuilder.echo(machine: machine, keyPath: keyPath)
            let result = try await ssh.run(command)
            guard result.exitCode == 0, result.stdout.contains("ok") else {
                return ActionReport(succeeded: false, message: SSHFailureFormatting.message(for: result))
            }
            return ActionReport(succeeded: true, message: FobCopy.connected)
        } catch let error as InputError {
            return ActionReport(succeeded: false, message: error.description)
        } catch {
            return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
        }
    }

    public func trust(machine: Machine, keyPath: String, replaceExisting: Bool) async -> ActionReport {
        if let message = Validation.machineMessage(machine) {
            return ActionReport(succeeded: false, message: message)
        }
        if replaceExisting {
            do {
                let command = try CommandBuilder.forgetKnownHost(machine: machine)
                _ = try await ssh.run(command)
            } catch {
                return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
            }
        }
        do {
            let command = try CommandBuilder.echoTrustingNewHost(machine: machine, keyPath: keyPath)
            let result = try await ssh.run(command)
            guard result.exitCode == 0, result.stdout.contains("ok") else {
                return ActionReport(succeeded: false, message: SSHFailureFormatting.message(for: result))
            }
            return ActionReport(succeeded: true, message: FobCopy.connected)
        } catch {
            return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
        }
    }

    public func run(button: CommandButton, machine: Machine, keyPath: String) async -> ActionReport {
        if let message = Validation.machineMessage(machine) ?? Validation.buttonMessage(button) {
            return ActionReport(succeeded: false, message: message)
        }
        let result: SSHResult
        do {
            let command = try CommandBuilder.run(machine: machine, keyPath: keyPath, remote: button.command)
            result = try await ssh.run(command, timeout: TimeInterval(button.timeoutSeconds))
        } catch let error as InputError {
            return ActionReport(succeeded: false, message: error.description)
        } catch {
            return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
        }
        let reading = ResultReading.message(command: button.command, result: result)
        return ActionReport(succeeded: reading.succeeded, message: reading.message)
    }

    public func revokeLoginKey(machine: Machine, keyPath: String, publicKeyLine: String) async -> ActionReport {
        guard KeyMaterial.isInstallablePublicKey(publicKeyLine) else {
            return ActionReport(succeeded: false, message: InputError.publicKey.description)
        }
        if let message = Validation.machineMessage(machine) {
            return ActionReport(succeeded: false, message: message)
        }
        do {
            let command = try CommandBuilder.revokeAuthorizedKey(
                machine: machine,
                keyPath: keyPath,
                publicKeyLine: publicKeyLine
            )
            let result = try await ssh.run(command, timeout: TimeInterval(max(machine.connectTimeoutSeconds, 3) + 5))
            guard result.exitCode == 0 else {
                return ActionReport(succeeded: false, message: SSHFailureFormatting.message(for: result))
            }
            return ActionReport(succeeded: true, message: "Removed the login key from \(machine.name).")
        } catch let error as InputError {
            return ActionReport(succeeded: false, message: error.description)
        } catch {
            return ActionReport(succeeded: false, message: FobCopy.couldNotRunSSH)
        }
    }
}
