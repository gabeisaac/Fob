import Foundation
import FobCore

actor MockSSH: SSHExecuting {
    private var results: [SSHResult]
    private var calls: [SSHCommand] = []
    private var passwords: [String] = []
    private var leaked = false

    init(_ results: [SSHResult] = []) {
        self.results = results
    }

    func run(_ command: SSHCommand) async throws -> SSHResult {
        try deliver(command)
    }

    func run(_ command: SSHCommand, password: String) async throws -> SSHResult {
        passwords.append(password)
        leaked = command.arguments.contains { $0.contains(password) }
        return try deliver(command)
    }

    func run(_ command: SSHCommand, timeout: TimeInterval) async throws -> SSHResult {
        try deliver(command)
    }

    func recordedCalls() -> [SSHCommand] {
        calls
    }

    func passwordWasLeaked() -> Bool {
        leaked
    }

    private func deliver(_ command: SSHCommand) throws -> SSHResult {
        calls.append(command)
        if results.isEmpty {
            return SSHResult(exitCode: 255, stdout: "", stderr: "unexpected ssh call")
        }
        return results.removeFirst()
    }
}

func sampleMachine(name: String = "Homelab", host: String = "bridge.example", user: String = "wake") -> Machine {
    Machine(name: name, host: host, user: user)
}

func sampleButton(
    machine: Machine,
    title: String = "Uptime",
    command: String = "uptime",
    confirm: Bool = true
) -> CommandButton {
    CommandButton(machineID: machine.id, title: title, command: command, confirm: confirm)
}

let samplePublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA fob"
