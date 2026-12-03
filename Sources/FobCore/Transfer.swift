import Foundation

public struct PortableCopy: Codable, Equatable, Sendable {
    public var machines: [Machine]
    public var buttons: [CommandButton]

    public init(machines: [Machine], buttons: [CommandButton]) {
        self.machines = machines
        self.buttons = buttons
    }
}

public enum PortableCopyError: Error, Equatable, CustomStringConvertible {
    case containsKey
    case unreadable

    public var description: String {
        switch self {
        case .containsKey:
            return "That file contains a private key. Fob will not import it."
        case .unreadable:
            return "That file is not a Fob machine list."
        }
    }
}

public enum ImportMode: Equatable, Sendable {
    case replace
    case add
}

public enum PortableTransfer {
    public static func data(machines: [Machine], buttons: [CommandButton]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(make(machines: machines, buttons: buttons))
    }

    public static func make(machines: [Machine], buttons: [CommandButton]) -> PortableCopy {
        PortableCopy(machines: machines, buttons: buttons.map(withoutResult))
    }

    public static func load(_ data: Data) throws -> PortableCopy {
        let text = String(data: data, encoding: .utf8) ?? ""
        if text.contains("PRIVATE KEY") {
            throw PortableCopyError.containsKey
        }
        do {
            return try JSONDecoder().decode(PortableCopy.self, from: data)
        } catch {
            throw PortableCopyError.unreadable
        }
    }

    /// Applies a portable list. The SSH key path and app settings stay as they are on this Mac.
    public static func apply(_ copy: PortableCopy, to state: PersistedState, mode: ImportMode) -> PersistedState {
        let incomingMachines = copy.machines.filter { Validation.machineMessage($0) == nil }
        let incomingButtons = copy.buttons.map(withoutResult).filter { Validation.buttonMessage($0) == nil }
        let machines: [Machine]
        let buttons: [CommandButton]
        switch mode {
        case .replace:
            let ids = Set(incomingMachines.map(\.id))
            machines = incomingMachines
            buttons = incomingButtons.filter { ids.contains($0.machineID) }
        case .add:
            var kept = state.machines
            var keptButtons = state.buttons
            var importedIDs: [UUID: UUID] = [:]
            let existing = Set(state.machines.map(identityKey))
            for machine in incomingMachines {
                if existing.contains(identityKey(machine)) { continue }
                var stored = machine
                if kept.contains(where: { $0.id == stored.id }) {
                    stored.id = UUID()
                }
                importedIDs[machine.id] = stored.id
                kept.append(stored)
            }
            for button in incomingButtons {
                guard let machineID = importedIDs[button.machineID] else { continue }
                var stored = button
                stored.machineID = machineID
                if keptButtons.contains(where: { $0.id == stored.id }) {
                    stored.id = UUID()
                }
                keptButtons.append(stored)
            }
            machines = kept
            buttons = keptButtons
        }
        return PersistedState(
            machines: machines,
            buttons: buttons,
            sshKeyPath: state.sshKeyPath,
            settings: state.settings
        )
    }

    private static func withoutResult(_ button: CommandButton) -> CommandButton {
        var copy = button
        copy.lastResult = ""
        return copy
    }

    private static func identityKey(_ machine: Machine) -> String {
        let host = Validation.trimmed(machine.host).lowercased()
        let user = Validation.trimmed(machine.user)
        return "\(host)|\(user)|\(machine.port)"
    }
}
