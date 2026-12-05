import AppKit
import SwiftUI
import UniformTypeIdentifiers
import FobCore

struct ContentView: View {
    @EnvironmentObject private var model: FobModel
    @EnvironmentObject private var updater: MacUpdater
    @State private var pendingRun: CommandButton?
    @State private var addingButton = false
    @State private var editingButton: CommandButton?
    @State private var showSettings = false
    @State private var iconMachineID: UUID?
    @State private var pendingRemoveMachine: Machine?
    @State private var pendingRemoveButton: CommandButton?
    @State private var draggingMachineID: UUID?
    @State private var gridMachineIDs: Set<UUID> = []
    @State private var showAbout = false

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                allDevicesRow
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                Divider()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(model.machines) { machine in
                            machineRow(machine)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
            .navigationTitle("")
            .modifier(RemoveAutomaticTitle())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Button {
                        model.showAppSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(.borderless)
                    .help("Settings")
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .toolbar {
                FobWindowTitle { showAbout = true }
                ToolbarItem {
                    Button {
                        model.showAddMachine = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Add a machine")
                }
            }
        } detail: {
            if let machine = model.selectedMachine {
                machineDetail(machine)
            } else if model.machines.isEmpty {
                emptyDevices
            } else {
                deviceGrid
            }
        }
        .toolbar {
            if let version = updater.availableVersion {
                ToolbarItem(placement: .primaryAction) {
                    Button(updateButtonTitle) {
                        updater.installOfferedUpdate()
                    }
                    .disabled(updater.isBusy)
                    .help("Install Fob \(version) and restart.")
                }
            }
        }
        .toolbarBackground(Brand.gradient, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .toolbarColorScheme(.dark, for: .windowToolbar)
        .background(WindowTitleHider())
        .modifier(RemoveAutomaticTitle())
        .sheet(isPresented: $showAbout) {
            AboutGuide()
        }
        .sheet(isPresented: $model.showAddMachine) {
            PairSheet(title: "Add Machine", machine: nil) { name, host, user, password in
                model.pair(name: name, host: host, user: user, password: password)
            }
        }
        .sheet(isPresented: $model.showPairAgain) {
            if let machine = model.selectedMachine {
                PairSheet(title: "Pair Again", machine: machine) { _, _, _, password in
                    model.pairAgain(machine, password: password)
                }
            }
        }
        .sheet(isPresented: $addingButton) {
            if let machine = model.selectedMachine {
                ButtonSheet(button: nil, asksByDefault: model.settings.confirmNewButtons) { title, command, confirm, showResult, timeout, icon in
                    model.addButton(
                        machineID: machine.id,
                        title: title,
                        command: command,
                        confirm: confirm,
                        showResult: showResult,
                        timeout: timeout,
                        icon: icon
                    )
                }
            }
        }
        .sheet(item: $editingButton) { button in
            ButtonSheet(button: button, asksByDefault: model.settings.confirmNewButtons, onAskDelete: {
                let removing = button
                editingButton = nil
                DispatchQueue.main.async { pendingRemoveButton = removing }
            }) { title, command, confirm, showResult, timeout, icon in
                var copy = button
                copy.title = title
                copy.command = command
                copy.confirm = confirm
                copy.showResult = showResult
                copy.timeoutSeconds = timeout
                copy.icon = icon
                return model.updateButton(copy)
            }
        }
        .sheet(isPresented: $showSettings) {
            if let machine = model.selectedMachine {
                MachineSettingsSheet(machine: machine) { updated in
                    model.updateMachine(updated)
                } onTest: {
                    model.test(machine)
                } onTrust: {
                    model.trust(machine, replaceExisting: false)
                } onReplace: {
                    model.trust(machine, replaceExisting: true)
                } onPairAgain: {
                    showSettings = false
                    model.showPairAgain = true
                }                 onDelete: {
                    let removing = machine
                    showSettings = false
                    DispatchQueue.main.async { pendingRemoveMachine = removing }
                }
            }
        }
        .sheet(isPresented: $model.showAppSettings) {
            AppSettingsSheet()
        }
        .sheet(item: $model.offerStartersFor) { machine in
            StarterSheet(machine: machine)
        }
        .sheet(item: $model.commandResult) { result in
            ResultPopup(result: result)
        }
        .onAppear {
            guard LaunchRequest.showSettings else { return }
            LaunchRequest.showSettings = false
            model.showAppSettings = true
        }
        .preferredColorScheme(model.interfaceScheme)
        .onReceive(DistributedNotificationCenter.default().publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))) { _ in
            model.refreshSystemAppearance()
        }
        .sheet(item: $pendingRemoveMachine) { machine in
            RemoveMachineSheet(machine: machine) { revoke in
                model.removeMachine(machine, revokeKey: revoke)
            }
        }
        .confirmationDialog(
            "Remove \(pendingRemoveButton?.title ?? "this button")?",
            isPresented: Binding(get: { pendingRemoveButton != nil }, set: { if !$0 { pendingRemoveButton = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let pendingRemoveButton { model.deleteButton(pendingRemoveButton.id) }
                self.pendingRemoveButton = nil
            }
            Button("Cancel", role: .cancel) { pendingRemoveButton = nil }
        } message: {
            Text("Removes this button from Fob. The machine is left as it is.")
        }
        .confirmationDialog(
            "Run \(pendingRun?.title ?? "this")?",
            isPresented: Binding(get: { pendingRun != nil }, set: { if !$0 { pendingRun = nil } }),
            titleVisibility: .visible
        ) {
            Button("Run") {
                if let pendingRun { model.run(pendingRun) }
                self.pendingRun = nil
            }
            Button("Cancel", role: .cancel) { pendingRun = nil }
        } message: {
            Text(pendingRun?.command ?? "")
        }
    }

    @ViewBuilder
    private func machineDetail(_ machine: Machine) -> some View {
        let rows = model.buttons(for: machine)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                IconTile(icon: machine.icon, size: 20)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(machine.name)
                        .font(.title2)
                    Text("\(machine.user)@\(machine.host)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    if gridMachineIDs.contains(machine.id) {
                        gridMachineIDs.remove(machine.id)
                    } else {
                        gridMachineIDs.insert(machine.id)
                    }
                } label: {
                    Image(systemName: gridMachineIDs.contains(machine.id) ? "list.bullet" : "square.grid.2x2")
                }
                .buttonStyle(.borderless)
                .help(gridMachineIDs.contains(machine.id) ? "Show as a list" : "Show as a grid")
                .disabled(rows.isEmpty)
                Button("Add Button") { addingButton = true }
                Button("Settings") { showSettings = true }
            }
            statusBanner(for: machine)
            if rows.isEmpty {
                Text("No buttons yet. Add one, such as Reboot or Uptime.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else if gridMachineIDs.contains(machine.id) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, button in
                            buttonBubble(button, index: index, count: rows.count, machineBusy: model.busyMachineIDs.contains(machine.id))
                        }
                    }
                }
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, button in
                            buttonBubble(button, index: index, count: rows.count, machineBusy: model.busyMachineIDs.contains(machine.id))
                        }
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var allDevicesRow: some View {
        let selected = model.selectedMachineID == nil
        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Brand.gradient)
                .frame(width: 3, height: 28)
                .opacity(selected ? 1 : 0)
            Image(systemName: "square.grid.2x2")
                .frame(width: 26, height: 26)
            Text("All devices")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { model.selectedMachineID = nil }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.06) : Color.clear)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("All devices")
    }

    private var emptyDevices: some View {
        VStack(spacing: 14) {
            if let banner = model.banner {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            KeyFobMark()
                .frame(width: 44, height: 40)
            Text("Fob")
                .font(.title2)
            Brand.gradient
                .frame(width: 72, height: 2)
            Text("The password is used once to install a login key and is not saved.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button("Add Device") { model.showAddMachine = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var deviceGrid: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let banner = model.banner {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
            }
            deviceGridScroll
        }
    }

    private var deviceGridScroll: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 16)],
                spacing: 16
            ) {
                ForEach(model.machines) { machine in
                    Button {
                        model.selectedMachineID = machine.id
                    } label: {
                        VStack(spacing: 12) {
                            IconTile(icon: machine.icon, size: 28)
                                .frame(width: 56, height: 56)
                            VStack(spacing: 2) {
                                Text(machine.name)
                                    .font(.headline)
                                    .lineLimit(1)
                                Text(machine.host)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                        .padding(.horizontal, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor))
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu { machineMenu(machine) }
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func machineRow(_ machine: Machine) -> some View {
        let selected = model.selectedMachineID == machine.id
        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Brand.gradient)
                .frame(width: 3, height: 28)
                .opacity(selected ? 1 : 0)
            Button {
                iconMachineID = machine.id
            } label: {
                IconTile(icon: machine.icon, size: 14)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.borderless)
            .help("Change icon")
            .popover(isPresented: iconPopover(for: machine.id), arrowEdge: .trailing) {
                FobIconPicker(selected: machine.icon, fallback: .pc) { icon in
                    var copy = machine
                    copy.icon = icon.rawValue
                    _ = model.updateMachine(copy)
                    iconMachineID = nil
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(machine.name)
                Text(machine.host)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { model.selectedMachineID = machine.id }
        }
        .padding(.vertical, 6)
        .padding(.trailing, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onDrag {
            draggingMachineID = machine.id
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: UTType.plainText.identifier, visibility: .all) { completion in
                completion(Data(machine.id.uuidString.utf8), nil)
                return nil
            }
            return provider
        }
        .onDrop(of: [UTType.plainText], isTargeted: nil) { _ in
            guard let draggingMachineID else { return false }
            model.reorderMachine(draggingMachineID, to: machine.id)
            self.draggingMachineID = nil
            return true
        }
        .contextMenu { machineMenu(machine) }
    }

    @ViewBuilder
    private func machineMenu(_ machine: Machine) -> some View {
        let index = model.machines.firstIndex(where: { $0.id == machine.id })
        Button("Open") { model.selectedMachineID = machine.id }
        Button("Settings") {
            model.selectedMachineID = machine.id
            showSettings = true
        }
        Button("Move Up") { model.moveMachine(machine, by: -1) }
            .disabled(index == 0)
        Button("Move Down") { model.moveMachine(machine, by: 1) }
            .disabled(index == model.machines.count - 1)
        Divider()
        Button("Remove", role: .destructive) { pendingRemoveMachine = machine }
            .disabled(model.busyMachineIDs.contains(machine.id))
    }

    @ViewBuilder
    private func statusBanner(for machine: Machine) -> some View {
        if let banner = model.banner {
            VStack(alignment: .leading, spacing: 8) {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if banner == ResultReading.sudoNeedsARule {
                    SudoRuleBlock(user: machine.user, showsHeading: false)
                }
                if banner == SSHFailureFormatting.unknownHostKey {
                    Button("Trust host key") { model.trust(machine, replaceExisting: false) }
                        .disabled(model.busyMachineIDs.contains(machine.id))
                }
                if banner == SSHFailureFormatting.hostKeyChanged {
                    Button("Trust new key") { model.trust(machine, replaceExisting: true) }
                        .disabled(model.busyMachineIDs.contains(machine.id))
                }
            }
        }
    }

    private func buttonBubble(_ button: CommandButton, index: Int, count: Int, machineBusy: Bool) -> some View {
        let running = model.busyButtonIDs.contains(button.id)
        return HStack(spacing: 0) {
            RunningEdge(running: running)
            Button {
                if model.tapped(button) {
                    pendingRun = button
                } else {
                    model.run(button)
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    FobGlyph(icon: button.icon, fallback: .terminal)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(buttonStatusTitle(button))
                                .font(.headline)
                            if running {
                                ProgressView().controlSize(.small)
                            }
                        }
                        Text(button.command)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 14)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(machineBusy)

            HStack(alignment: .center, spacing: 12) {
                if running {
                    Button("Stop") { model.stop(button) }
                        .help("Stop this command")
                }

                VStack(spacing: 4) {
                    Button { model.move(button, by: -1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0 || running)
                    Button { model.move(button, by: 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == count - 1 || running)
                }
                .buttonStyle(.borderless)
                .help("Reorder")

                Button { editingButton = button } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(.borderless)
                .help("Button settings")
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 14)
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(nsColor: .separatorColor)))
        .contextMenu {
            Button("Run") {
                if model.tapped(button) {
                    pendingRun = button
                } else {
                    model.run(button)
                }
            }
            .disabled(machineBusy)
            Button("Button Settings") { editingButton = button }
            Button("Move Up") { model.move(button, by: -1) }
                .disabled(index == 0)
            Button("Move Down") { model.move(button, by: 1) }
                .disabled(index == count - 1)
            Divider()
            Button("Remove", role: .destructive) { pendingRemoveButton = button }
                .disabled(running)
        }
    }

    private func buttonStatusTitle(_ button: CommandButton) -> String {
        if model.busyButtonIDs.contains(button.id) { return button.title }
        if model.sentButtonIDs.contains(button.id) { return "Sent" }
        if model.failedButtonIDs.contains(button.id) { return "Failed" }
        return button.title
    }

    private var updateButtonTitle: String {
        switch updater.phase {
        case .downloading:
            return "Downloading…"
        case .installing:
            return "Installing…"
        case .idle, .checking:
            return "Update"
        }
    }

    private func iconPopover(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { iconMachineID == id },
            set: { if !$0, iconMachineID == id { iconMachineID = nil } }
        )
    }
}

private struct FobHeading: View {
    var onAbout: () -> Void

    var body: some View {
        Button(action: onAbout) {
            HStack(spacing: 7) {
                KeyFobMark()
                    .frame(width: 22, height: 20)
                Text("Fob")
                    .font(.system(size: 16, weight: .semibold))
                    .italic()
            }
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help("About Fob")
        .accessibilityLabel("Fob")
        .accessibilityHint("About and how to use Fob")
    }
}

private struct FobWindowTitle: ToolbarContent {
    var onAbout: () -> Void

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .navigation) {
                FobHeading(onAbout: onAbout)
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) {
                FobHeading(onAbout: onAbout)
            }
        }
    }
}

private struct RunningEdge: View {
    var running: Bool
    @State private var dimmed = false

    var body: some View {
        Brand.gradient
            .frame(width: 4)
            .opacity(running && dimmed ? 0.28 : 1)
            .onAppear { pulse(running) }
            .onChange(of: running) { pulse($0) }
    }

    private func pulse(_ isRunning: Bool) {
        dimmed = false
        guard isRunning else { return }
        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
            dimmed = true
        }
    }
}

private struct PairSheet: View {
    var title: String
    var machine: Machine?
    var onPair: (String, String, String, String) -> Void
    @EnvironmentObject private var model: FobModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var nearby = NearbySSH()
    @State private var name = ""
    @State private var host = ""
    @State private var user = ""
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2)
            TextField("Name", text: $name)
            if !nearby.machines.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Nearby")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HelpMark(text: FobHelp.nearby)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(nearby.machines) { item in
                            Button {
                                host = item.host
                                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    name = item.name
                                }
                            } label: {
                                HStack {
                                    Text(item.name)
                                    Spacer()
                                    Text(item.host)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 120)
            }
            HStack(spacing: 8) {
                TextField("Host", text: $host)
                HelpMark(text: FobHelp.host)
            }
            HStack(spacing: 8) {
                TextField("SSH user", text: $user)
                HelpMark(text: FobHelp.sshUser)
            }
            SecureField("SSH password", text: $password)
            if let banner = model.banner {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("The password is used once to install a login key and is not saved.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Pair") {
                    onPair(name, host, user, password)
                    password = ""
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.isPairing || name.trimmingCharacters(in: .whitespaces).isEmpty || host.isEmpty || user.isEmpty || password.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            name = machine?.name ?? ""
            host = machine?.host ?? ""
            user = machine?.user ?? ""
            nearby.start()
        }
        .onDisappear { nearby.stop() }
    }
}

private struct StarterSheet: View {
    var machine: Machine
    @EnvironmentObject private var model: FobModel
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String>

    init(machine: Machine) {
        self.machine = machine
        _chosen = State(initialValue: Set(ButtonRules.starterOffers.filter(\.startsOn).map(\.title)))
    }

    var body: some View {
        let showsRule = ButtonRules.starterOffers.contains { $0.needsSudoRule && chosen.contains($0.title) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Add buttons").font(.title2)
            Text("These run on \(machine.name). You can change them later.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(ButtonRules.starterOffers) { offer in
                Toggle(isOn: binding(offer.title)) {
                    HelpLabel(offer.title, help: FobHelp.starter(offer))
                }
            }
            if showsRule {
                Text("Add this rule for \(machine.user) before those buttons will work: \(ButtonRules.sudoRule(for: machine.user))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            HStack {
                Spacer()
                Button("Not now") { dismiss() }
                Button("Add") {
                    let offers = ButtonRules.starterOffers.filter { chosen.contains($0.title) }
                    model.addStarters(machine, offers: offers)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func binding(_ title: String) -> Binding<Bool> {
        Binding(
            get: { chosen.contains(title) },
            set: { on in
                if on { chosen.insert(title) } else { chosen.remove(title) }
            }
        )
    }
}

private struct ButtonSheet: View {
    var button: CommandButton?
    var asksByDefault: Bool
    var onAskDelete: (() -> Void)? = nil
    var onSave: (String, String, Bool, Bool, Int, String) -> Bool
    @EnvironmentObject private var model: FobModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var command = ""
    @State private var confirm = true
    @State private var showResult = false
    @State private var timeout = 20
    @State private var icon = FobIcon.terminal.rawValue
    @State private var showIcons = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(button == nil ? "Add Button" : "Button Settings").font(.title2)
            TextField("Name", text: $title)
            TextField("Command", text: $command)
            HStack(spacing: 10) {
                FobGlyph(icon: icon, fallback: .terminal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Icon")
                    Text(FobIcon.title(for: icon, fallback: .terminal))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Choose Icon") { showIcons = true }
            }
            .popover(isPresented: $showIcons, arrowEdge: .bottom) {
                FobIconPicker(selected: icon, fallback: .terminal) { picked in
                    icon = picked.rawValue
                    showIcons = false
                }
            }
            if button == nil {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading) {
                    ForEach(ButtonRules.suggestions, id: \.title) { suggestion in
                        Button(suggestion.title) {
                            title = suggestion.title
                            command = suggestion.command
                        }
                    }
                }
            }
            if let banner = model.banner {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Toggle(isOn: $confirm) {
                HelpLabel("Ask before running", help: FobHelp.askBeforeRunning)
            }
            Toggle(isOn: $showResult) {
                HelpLabel("Show the result", help: FobHelp.showResult)
            }
            Stepper(value: $timeout, in: 3...120) {
                HelpLabel("Stop after \(timeout) seconds", help: FobHelp.commandTimeout)
            }
            HStack {
                if onAskDelete != nil {
                    Button("Delete", role: .destructive) { onAskDelete?() }
                        .disabled(button.map { model.busyButtonIDs.contains($0.id) } ?? false)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    if onSave(title, command, confirm, showResult, timeout, icon) { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || command.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear {
            if let button {
                title = button.title
                command = button.command
                confirm = button.confirm
                showResult = button.showResult
                timeout = button.timeoutSeconds
                icon = FobIcon.symbol(for: button.icon, fallback: .terminal)
            } else {
                confirm = asksByDefault
            }
        }
    }
}

private struct MachineSettingsSheet: View {
    var machine: Machine
    var onSave: (Machine) -> Bool
    var onTest: () -> Void
    var onTrust: () -> Void
    var onReplace: () -> Void
    var onPairAgain: () -> Void
    var onDelete: () -> Void
    @EnvironmentObject private var model: FobModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var host = ""
    @State private var user = ""
    @State private var port = 22
    @State private var timeout = 8
    @State private var icon = FobIcon.pc.rawValue
    @State private var showIcons = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Machine Settings").font(.title2)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Name", text: $name)
                    HStack(spacing: 8) {
                        TextField("Host", text: $host)
                        HelpMark(text: FobHelp.host)
                    }
                    HStack(spacing: 8) {
                        TextField("SSH user", text: $user)
                        HelpMark(text: FobHelp.sshUser)
                    }
                    SudoRuleBlock(user: user, showsHeading: true)
                    HStack(spacing: 10) {
                        FobGlyph(icon: icon, fallback: .pc)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Icon")
                            Text(FobIcon.title(for: icon, fallback: .pc))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Choose Icon") { showIcons = true }
                    }
                    .popover(isPresented: $showIcons, arrowEdge: .bottom) {
                        FobIconPicker(selected: icon, fallback: .pc) { picked in
                            icon = picked.rawValue
                            showIcons = false
                        }
                    }
                    Stepper(value: $port, in: 1...65535) {
                        HelpLabel("SSH port: \(port)", help: FobHelp.sshPort)
                    }
                    Stepper(value: $timeout, in: 3...60) {
                        HelpLabel("Connect timeout: \(timeout) seconds", help: FobHelp.connectTimeout)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Button("Test") { onTest() }
                        HelpMark(text: FobHelp.testConnection)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Button("Trust host key") { onTrust() }
                        HelpMark(text: FobHelp.trustHostKey)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Button("Replace saved host key") { onReplace() }
                        HelpMark(text: FobHelp.replaceHostKey)
                    }
                    if let banner = model.banner {
                        Text(banner)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Button("Pair Again") { onPairAgain() }
                HelpMark(text: FobHelp.pairAgain)
                Button("Delete", role: .destructive) { onDelete() }
                    .disabled(model.busyMachineIDs.contains(machine.id))
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    var copy = machine
                    copy.name = name
                    copy.host = host
                    copy.user = user
                    copy.port = port
                    copy.connectTimeoutSeconds = timeout
                    copy.icon = FobIcon.symbol(for: icon, fallback: .pc)
                    if onSave(copy) { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520, height: 460)
        .onAppear {
            name = machine.name
            host = machine.host
            user = machine.user
            port = machine.port
            timeout = machine.connectTimeoutSeconds
            icon = machine.icon
        }
    }
}

private struct SudoRuleBlock: View {
    var user: String
    var showsHeading: Bool
    @State private var copied = false

    var body: some View {
        let rule = ButtonRules.sudoRule(for: user)
        VStack(alignment: .leading, spacing: 4) {
            if showsHeading {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Passwordless sudo")
                        .font(.headline)
                    HelpMark(text: FobHelp.sudoRule)
                }
            }
            Text(rule)
                .font(.caption.monospaced())
                .textSelection(.enabled)
            Button(copied ? "Copied" : "Copy") {
                copyToPasteboard(rule)
                copied = true
            }
            Text("The password is not sent.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct RemoveMachineSheet: View {
    var machine: Machine
    var onConfirm: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var revoke = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remove \(machine.name)?")
                .font(.title2)
            Text("Removes it from Fob. The login key stays on the machine unless you also remove it below.")
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: $revoke) {
                HelpLabel("Also remove the login key from the machine", help: FobHelp.removeLoginKey(on: "Mac"))
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Remove", role: .destructive) {
                    onConfirm(revoke)
                    dismiss()
                }
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

private func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
