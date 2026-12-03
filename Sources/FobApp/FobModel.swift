import Foundation
import SwiftUI
import FobCore

@MainActor
final class FobModel: ObservableObject {
    @Published private(set) var machines: [Machine]
    @Published private(set) var buttons: [CommandButton]
    @Published var selectedMachineID: UUID?
    @Published var banner: String?
    @Published var showAddMachine = false
    @Published private(set) var isPairing = false
    @Published var showPairAgain = false
    @Published var showAppSettings = false
    @Published var commandResult: CommandResult?
    @Published private(set) var settings: AppSettings
    @Published var interfaceScheme: ColorScheme
    @Published var busyMachineIDs: Set<UUID> = []
    @Published var busyButtonIDs: Set<UUID> = []
    @Published var sentButtonIDs: Set<UUID> = []
    @Published var failedButtonIDs: Set<UUID> = []
    @Published var offerStartersFor: Machine?

    private var sshKeyPath: String
    private let store: Store
    private let engine: FobEngine
    private var runningTasks: [UUID: Task<Void, Never>] = [:]
    private var stoppedButtonIDs: Set<UUID> = []

    init(store: Store = Store(), engine: FobEngine = FobEngine(ssh: ProcessSSHService())) {
        self.store = store
        self.engine = engine
        let state = store.load()
        machines = state.machines
        buttons = state.buttons.map { button in
            var copy = button
            if copy.lastResult == "Running…" { copy.lastResult = "" }
            return copy
        }
        sshKeyPath = state.sshKeyPath
        settings = state.settings
        interfaceScheme = Self.scheme(for: state.settings.appearance)
        selectedMachineID = nil
    }

    var selectedMachine: Machine? {
        machines.first { $0.id == selectedMachineID }
    }

    var menuBarMachine: Machine? {
        if let id = settings.menuBarMachineID, let machine = machines.first(where: { $0.id == id }) {
            return machine
        }
        return machines.first
    }

    func buttons(for machine: Machine) -> [CommandButton] {
        ButtonRules.buttons(for: machine.id, in: buttons)
    }

    func pair(name: String, host: String, user: String, password: String) {
        let machine = Machine(
            name: Validation.trimmed(name),
            host: Validation.trimmed(host),
            user: Validation.trimmed(user)
        )
        if let message = Validation.machineMessage(machine) {
            banner = message
            return
        }
        banner = nil
        isPairing = true
        busyMachineIDs.insert(machine.id)
        let directory = store.fileURL.deletingLastPathComponent()
        Task {
            let pair: (privateKeyPath: String, publicKeyLine: String)
            do {
                pair = try ManagedKey.loadOrCreate(in: directory)
            } catch let error as KeyLoginError {
                busyMachineIDs.remove(machine.id)
                isPairing = false
                banner = error.description
                return
            } catch {
                busyMachineIDs.remove(machine.id)
                isPairing = false
                banner = KeyLoginError.couldNotCreateKey.description
                return
            }
            let report = await engine.pair(
                machine: machine,
                publicKeyLine: pair.publicKeyLine,
                privateKeyPath: pair.privateKeyPath,
                password: password
            )
            busyMachineIDs.remove(machine.id)
            isPairing = false
            if let path = report.sshKeyPath {
                sshKeyPath = path
            }
            banner = report.message
            guard report.succeeded else {
                persist()
                return
            }
            machines.append(machine)
            selectedMachineID = machine.id
            showAddMachine = false
            offerStartersFor = machine
            persist()
        }
    }

    func pairAgain(_ machine: Machine, password: String) {
        guard let index = machines.firstIndex(where: { $0.id == machine.id }) else { return }
        if let message = Validation.machineMessage(machine) {
            banner = message
            return
        }
        banner = nil
        isPairing = true
        busyMachineIDs.insert(machine.id)
        let directory = store.fileURL.deletingLastPathComponent()
        let existingPath = sshKeyPath
        Task {
            let pair: (privateKeyPath: String, publicKeyLine: String)
            do {
                pair = try ManagedKey.loadOrCreate(in: directory)
            } catch {
                busyMachineIDs.remove(machine.id)
                isPairing = false
                banner = KeyLoginError.couldNotCreateKey.description
                return
            }
            let path = existingPath.isEmpty ? pair.privateKeyPath : existingPath
            let report = await engine.pair(
                machine: machine,
                publicKeyLine: pair.publicKeyLine,
                privateKeyPath: path,
                password: password
            )
            busyMachineIDs.remove(machine.id)
            isPairing = false
            if let saved = report.sshKeyPath { sshKeyPath = saved }
            banner = report.message
            guard report.succeeded else { return }
            machines[index] = machine
            showPairAgain = false
            persist()
        }
    }

    @discardableResult
    func updateMachine(_ machine: Machine) -> Bool {
        guard let index = machines.firstIndex(where: { $0.id == machine.id }) else { return false }
        if let message = Validation.machineMessage(machine) {
            banner = message
            return false
        }
        machines[index] = machine
        banner = nil
        persist()
        return true
    }

    func deleteMachine(_ id: UUID) {
        machines.removeAll { $0.id == id }
        buttons.removeAll { $0.machineID == id }
        if selectedMachineID == id { selectedMachineID = nil }
        if settings.menuBarMachineID == id { settings.menuBarMachineID = nil }
        persist()
    }

    func moveMachines(from source: IndexSet, to destination: Int) {
        machines.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    func moveMachine(_ machine: Machine, by offset: Int) {
        guard let index = machines.firstIndex(where: { $0.id == machine.id }) else { return }
        let next = index + offset
        guard machines.indices.contains(next) else { return }
        machines.swapAt(index, next)
        persist()
    }

    func reorderMachine(_ id: UUID, to targetID: UUID) {
        guard id != targetID,
              let from = machines.firstIndex(where: { $0.id == id }),
              let to = machines.firstIndex(where: { $0.id == targetID }) else { return }
        machines.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        persist()
    }

    func removeMachine(_ machine: Machine, revokeKey: Bool) {
        guard !busyMachineIDs.contains(machine.id) else { return }
        guard revokeKey else {
            deleteMachine(machine.id)
            banner = nil
            return
        }
        guard !sshKeyPath.isEmpty else {
            banner = "The login key is still on \(machine.name)."
            return
        }
        let keyPath = sshKeyPath
        let id = machine.id
        let name = machine.name
        busyMachineIDs.insert(id)
        Task {
            let line: String
            do {
                line = try ManagedKey.publicKeyLine(forPrivateKey: keyPath)
            } catch {
                busyMachineIDs.remove(id)
                banner = "The login key is still on \(name)."
                return
            }
            let report = await engine.revokeLoginKey(machine: machine, keyPath: keyPath, publicKeyLine: line)
            busyMachineIDs.remove(id)
            guard report.succeeded, machines.contains(where: { $0.id == id }) else {
                banner = "The login key is still on \(name). \(report.message)"
                return
            }
            deleteMachine(id)
            banner = "Removed the login key from \(name)."
        }
    }

    @discardableResult
    func addButton(
        machineID: UUID,
        title: String,
        command: String,
        confirm: Bool,
        showResult: Bool,
        timeout: Int,
        icon: String = FobIcon.terminal.rawValue
    ) -> Bool {
        let button = CommandButton(
            machineID: machineID,
            title: Validation.trimmed(title),
            command: Validation.trimmed(command),
            confirm: confirm,
            showResult: showResult,
            timeoutSeconds: timeout,
            order: (buttons.filter { $0.machineID == machineID }.map(\.order).max() ?? -1) + 1,
            icon: FobIcon.symbol(for: icon, fallback: .terminal)
        )
        if let message = Validation.buttonMessage(button) {
            banner = message
            return false
        }
        buttons.append(button)
        banner = nil
        persist()
        return true
    }

    @discardableResult
    func updateButton(_ button: CommandButton) -> Bool {
        guard let index = buttons.firstIndex(where: { $0.id == button.id }) else { return false }
        var copy = button
        copy.title = Validation.trimmed(copy.title)
        copy.command = Validation.trimmed(copy.command)
        copy.icon = FobIcon.symbol(for: copy.icon, fallback: .terminal)
        if let message = Validation.buttonMessage(copy) {
            banner = message
            return false
        }
        buttons[index] = copy
        banner = nil
        persist()
        return true
    }

    func deleteButton(_ id: UUID) {
        guard !busyButtonIDs.contains(id) else { return }
        buttons.removeAll { $0.id == id }
        sentButtonIDs.remove(id)
        failedButtonIDs.remove(id)
        persist()
    }

    func move(_ button: CommandButton, by offset: Int) {
        var mine = ButtonRules.buttons(for: button.machineID, in: buttons)
        guard let index = mine.firstIndex(where: { $0.id == button.id }) else { return }
        let next = index + offset
        guard mine.indices.contains(next) else { return }
        mine.swapAt(index, next)
        for (order, item) in mine.enumerated() {
            if let stored = buttons.firstIndex(where: { $0.id == item.id }) {
                buttons[stored].order = order
            }
        }
        persist()
    }

    func tapped(_ button: CommandButton) -> Bool {
        ButtonRules.shouldConfirm(button)
    }

    func run(_ button: CommandButton) {
        guard let machine = machines.first(where: { $0.id == button.machineID }) else { return }
        guard !busyMachineIDs.contains(machine.id) else { return }
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before running a command."
            return
        }
        setResult("Running…", on: button.id)
        sentButtonIDs.remove(button.id)
        failedButtonIDs.remove(button.id)
        stoppedButtonIDs.remove(button.id)
        banner = nil
        busyMachineIDs.insert(machine.id)
        busyButtonIDs.insert(button.id)
        let keyPath = sshKeyPath
        let presentsResult = button.showResult
        let task = Task {
            let report = await engine.run(button: button, machine: machine, keyPath: keyPath)
            let stopped = Task.isCancelled || stoppedButtonIDs.contains(button.id)
            stoppedButtonIDs.remove(button.id)
            runningTasks[button.id] = nil
            busyMachineIDs.remove(machine.id)
            busyButtonIDs.remove(button.id)
            if stopped {
                setResult("Stopped.", on: button.id)
                banner = "Stopped."
                persist()
                return
            }
            setResult(report.message, on: button.id)
            if report.succeeded {
                banner = nil
                noteSent(button.id)
            } else {
                banner = firstLine(report.message)
                noteFailed(button.id)
            }
            if presentsResult {
                commandResult = CommandResult(
                    title: button.title,
                    machineName: machine.name,
                    text: report.message
                )
            }
            persist()
        }
        runningTasks[button.id] = task
    }

    func stop(_ button: CommandButton) {
        guard busyButtonIDs.contains(button.id) else { return }
        stoppedButtonIDs.insert(button.id)
        runningTasks[button.id]?.cancel()
    }

    func setAppearance(_ appearance: AppAppearance) {
        settings.appearance = appearance
        interfaceScheme = Self.scheme(for: appearance)
        persist()
    }

    func setConfirmNewButtons(_ enabled: Bool) {
        settings.confirmNewButtons = enabled
        persist()
    }

    func setMenuBarMachine(_ id: UUID?) {
        settings.menuBarMachineID = id
        persist()
    }

    func addStarters(_ machine: Machine, offers: [ButtonRules.StarterOffer]) {
        for offer in offers {
            _ = addButton(
                machineID: machine.id,
                title: offer.title,
                command: offer.command,
                confirm: settings.confirmNewButtons,
                showResult: false,
                timeout: 20
            )
        }
        offerStartersFor = nil
    }

    func refreshSystemAppearance() {
        guard settings.appearance == .system else { return }
        interfaceScheme = Self.scheme(for: .system)
    }

    func exportData() throws -> Data {
        try PortableTransfer.data(machines: machines, buttons: buttons)
    }

    func importPortable(_ data: Data, mode: ImportMode) throws {
        let copy = try PortableTransfer.load(data)
        let next = PortableTransfer.apply(
            copy,
            to: PersistedState(machines: machines, buttons: buttons, sshKeyPath: sshKeyPath, settings: settings),
            mode: mode
        )
        machines = next.machines
        buttons = next.buttons
        if let selectedMachineID, !machines.contains(where: { $0.id == selectedMachineID }) {
            self.selectedMachineID = nil
        }
        banner = nil
        persist()
    }

    func test(_ machine: Machine) {
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before testing it."
            return
        }
        busyMachineIDs.insert(machine.id)
        let keyPath = sshKeyPath
        Task {
            let report = await engine.test(machine: machine, keyPath: keyPath)
            busyMachineIDs.remove(machine.id)
            banner = report.message
        }
    }

    func trust(_ machine: Machine, replaceExisting: Bool) {
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before trusting its key."
            return
        }
        busyMachineIDs.insert(machine.id)
        let keyPath = sshKeyPath
        Task {
            let report = await engine.trust(machine: machine, keyPath: keyPath, replaceExisting: replaceExisting)
            busyMachineIDs.remove(machine.id)
            banner = report.message
        }
    }

    private func setResult(_ text: String, on id: UUID) {
        guard let index = buttons.firstIndex(where: { $0.id == id }) else { return }
        buttons[index].lastResult = text
    }

    private func noteSent(_ id: UUID) {
        failedButtonIDs.remove(id)
        sentButtonIDs.insert(id)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            sentButtonIDs.remove(id)
        }
    }

    private func noteFailed(_ id: UUID) {
        sentButtonIDs.remove(id)
        failedButtonIDs.insert(id)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            failedButtonIDs.remove(id)
        }
    }

    private func firstLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
    }

    private func persist() {
        do {
            try store.save(PersistedState(
                machines: machines,
                buttons: buttons,
                sshKeyPath: sshKeyPath,
                settings: settings
            ))
        } catch {
            banner = "Couldn't save Fob."
        }
    }

    private static func scheme(for appearance: AppAppearance) -> ColorScheme {
        switch appearance {
        case .light:
            return .light
        case .dark:
            return .dark
        case .system:
            let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") ?? ""
            return style.caseInsensitiveCompare("Dark") == .orderedSame ? .dark : .light
        }
    }
}

struct CommandResult: Identifiable, Equatable {
    var id = UUID()
    var title: String
    var machineName: String
    var text: String
}
