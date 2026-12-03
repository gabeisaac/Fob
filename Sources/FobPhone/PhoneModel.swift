import FobCore
import Foundation
import SwiftUI
import UIKit

struct CommandResult: Identifiable, Equatable {
    var id = UUID()
    var title: String
    var machineName: String
    var text: String
}

@MainActor
final class PhoneModel: ObservableObject {
    @Published private(set) var machines: [Machine]
    @Published private(set) var buttons: [CommandButton]
    @Published private(set) var settings: AppSettings
    @Published var interfaceScheme: ColorScheme
    @Published var banner: String?
    @Published var isPairing = false
    @Published var busyMachineIDs: Set<UUID> = []
    @Published var busyButtonIDs: Set<UUID> = []
    @Published var sentButtonIDs: Set<UUID> = []
    @Published var failedButtonIDs: Set<UUID> = []
    @Published var offerStartersFor: Machine?
    @Published var commandResult: CommandResult?
    @Published var transferMessage: String?
    @Published var gridMachineIDs: Set<UUID> = []

    private let store: Store
    private let engine: FobEngine
    private var sshKeyPath: String
    private var runningTasks: [UUID: Task<Void, Never>] = [:]
    private var stoppedButtonIDs: Set<UUID> = []
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    init() {
        let store = Store()
        let directory = store.fileURL.deletingLastPathComponent()
        self.store = store
        engine = FobEngine(ssh: PhoneSSHService(hostKeys: HostKeyStore(directory: directory)))
        let state = store.load()
        machines = state.machines
        buttons = state.buttons
        settings = state.settings
        sshKeyPath = state.sshKeyPath
        interfaceScheme = Self.scheme(for: state.settings.appearance)
    }

    func showsButtonGrid(_ id: UUID) -> Bool {
        gridMachineIDs.contains(id)
    }

    func toggleButtonGrid(_ id: UUID) {
        if gridMachineIDs.contains(id) {
            gridMachineIDs.remove(id)
        } else {
            gridMachineIDs.insert(id)
        }
    }

    func buttons(for machine: Machine) -> [CommandButton] {
        ButtonRules.buttons(for: machine.id, in: buttons)
    }

    func refreshSystemAppearance() {
        guard settings.appearance == .system else { return }
        interfaceScheme = Self.scheme(for: .system)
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
        holdBackground()
        let directory = store.fileURL.deletingLastPathComponent()
        Task {
            defer { releaseBackgroundIfIdle() }
            let created: (privateKeyPath: String, publicKeyLine: String)
            do {
                created = try ManagedKey.loadOrCreate(in: directory)
            } catch {
                busyMachineIDs.remove(machine.id)
                isPairing = false
                banner = KeyLoginError.couldNotCreateKey.description
                return
            }
            let report = await engine.pair(
                machine: machine,
                publicKeyLine: created.publicKeyLine,
                privateKeyPath: created.privateKeyPath,
                password: password
            )
            busyMachineIDs.remove(machine.id)
            isPairing = false
            if let path = report.sshKeyPath { sshKeyPath = path }
            banner = report.message
            guard report.succeeded else {
                persist()
                return
            }
            machines.append(machine)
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
        holdBackground()
        let directory = store.fileURL.deletingLastPathComponent()
        let existingPath = sshKeyPath
        Task {
            defer { releaseBackgroundIfIdle() }
            let created: (privateKeyPath: String, publicKeyLine: String)
            do {
                created = try ManagedKey.loadOrCreate(in: directory)
            } catch {
                busyMachineIDs.remove(machine.id)
                isPairing = false
                banner = KeyLoginError.couldNotCreateKey.description
                return
            }
            let path = existingPath.isEmpty ? created.privateKeyPath : existingPath
            let report = await engine.pair(
                machine: machine,
                publicKeyLine: created.publicKeyLine,
                privateKeyPath: path,
                password: password
            )
            busyMachineIDs.remove(machine.id)
            isPairing = false
            if let saved = report.sshKeyPath { sshKeyPath = saved }
            banner = report.message
            guard report.succeeded else { return }
            machines[index] = machine
            persist()
        }
    }

    func test(_ machine: Machine) {
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before running a command."
            return
        }
        guard !busyMachineIDs.contains(machine.id) else { return }
        banner = nil
        busyMachineIDs.insert(machine.id)
        holdBackground()
        let keyPath = sshKeyPath
        Task {
            defer { releaseBackgroundIfIdle() }
            let report = await engine.test(machine: machine, keyPath: keyPath)
            busyMachineIDs.remove(machine.id)
            banner = report.message
        }
    }

    func trust(_ machine: Machine, replaceExisting: Bool) {
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before running a command."
            return
        }
        guard !busyMachineIDs.contains(machine.id) else { return }
        banner = nil
        busyMachineIDs.insert(machine.id)
        holdBackground()
        let keyPath = sshKeyPath
        Task {
            defer { releaseBackgroundIfIdle() }
            let report = await engine.trust(machine: machine, keyPath: keyPath, replaceExisting: replaceExisting)
            busyMachineIDs.remove(machine.id)
            banner = report.succeeded ? nil : report.message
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
        let name = machine.name
        holdBackground()
        Task {
            defer { releaseBackgroundIfIdle() }
            let line: String
            do {
                line = try ManagedKey.publicKeyLine(forPrivateKey: keyPath)
            } catch {
                banner = "The login key is still on \(name)."
                return
            }
            let report = await engine.revokeLoginKey(machine: machine, keyPath: keyPath, publicKeyLine: line)
            guard report.succeeded else {
                banner = "The login key is still on \(name). \(report.message)"
                return
            }
            deleteMachine(machine.id)
            banner = "Removed the login key from \(name)."
        }
    }

    @discardableResult
    func addButton(machineID: UUID, title: String, command: String, confirm: Bool, showResult: Bool, timeout: Int, icon: String = FobIcon.terminal.rawValue) -> Bool {
        let order = buttons(for: Machine(id: machineID, name: "", host: "a", user: "a")).count
        let button = CommandButton(
            machineID: machineID,
            title: Validation.trimmed(title),
            command: Validation.trimmed(command),
            confirm: confirm,
            showResult: showResult,
            timeoutSeconds: timeout,
            order: order,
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

    func moveButton(_ button: CommandButton, by offset: Int) {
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

    func moveMachine(_ machine: Machine, by offset: Int) {
        guard let index = machines.firstIndex(where: { $0.id == machine.id }) else { return }
        let next = index + offset
        guard machines.indices.contains(next) else { return }
        machines.swapAt(index, next)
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

    func run(_ button: CommandButton) {
        guard let machine = machines.first(where: { $0.id == button.machineID }) else { return }
        guard !busyMachineIDs.contains(machine.id) else { return }
        guard !sshKeyPath.isEmpty else {
            banner = "Pair this machine before running a command."
            return
        }
        sentButtonIDs.remove(button.id)
        failedButtonIDs.remove(button.id)
        stoppedButtonIDs.remove(button.id)
        banner = nil
        busyMachineIDs.insert(machine.id)
        busyButtonIDs.insert(button.id)
        holdBackground()
        let keyPath = sshKeyPath
        let presentsResult = button.showResult
        let task = Task {
            let report = await engine.run(button: button, machine: machine, keyPath: keyPath)
            let stopped = Task.isCancelled || stoppedButtonIDs.contains(button.id)
            stoppedButtonIDs.remove(button.id)
            runningTasks[button.id] = nil
            busyMachineIDs.remove(machine.id)
            busyButtonIDs.remove(button.id)
            releaseBackgroundIfIdle()
            if stopped {
                banner = "Stopped."
                return
            }
            if report.succeeded {
                banner = nil
                noteSent(button.id)
            } else {
                banner = firstLine(report.message)
                noteFailed(button.id)
            }
            if presentsResult {
                commandResult = CommandResult(title: button.title, machineName: machine.name, text: report.message)
            }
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

    func exportFile() throws -> URL {
        let data = try PortableTransfer.data(machines: machines, buttons: buttons)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Fob.json")
        try data.write(to: url, options: .atomic)
        return url
    }

    func importPortable(_ data: Data, mode: ImportMode) {
        do {
            let copy = try PortableTransfer.load(data)
            let next = PortableTransfer.apply(
                copy,
                to: PersistedState(machines: machines, buttons: buttons, sshKeyPath: sshKeyPath, settings: settings),
                mode: mode
            )
            machines = next.machines
            buttons = next.buttons
            banner = nil
            transferMessage = "Imported. Pair once if this iPhone does not have the login key yet."
            persist()
        } catch let error as PortableCopyError {
            transferMessage = error.description
        } catch {
            transferMessage = PortableCopyError.unreadable.description
        }
    }

    private func deleteMachine(_ id: UUID) {
        for button in buttons where button.machineID == id {
            runningTasks[button.id]?.cancel()
            runningTasks[button.id] = nil
        }
        machines.removeAll { $0.id == id }
        let gone = buttons.filter { $0.machineID == id }.map(\.id)
        buttons.removeAll { $0.machineID == id }
        for buttonID in gone {
            sentButtonIDs.remove(buttonID)
            failedButtonIDs.remove(buttonID)
            busyButtonIDs.remove(buttonID)
        }
        busyMachineIDs.remove(id)
        if offerStartersFor?.id == id { offerStartersFor = nil }
        persist()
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

    private func holdBackground() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackground()
        }
    }

    private func releaseBackgroundIfIdle() {
        if busyMachineIDs.isEmpty && !isPairing {
            endBackground()
        }
    }

    private func endBackground() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private static func scheme(for appearance: AppAppearance) -> ColorScheme {
        switch appearance {
        case .light:
            return .light
        case .dark:
            return .dark
        case .system:
            return UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light
        }
    }
}
