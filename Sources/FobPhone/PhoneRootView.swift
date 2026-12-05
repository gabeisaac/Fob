import FobCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PhoneRootView: View {
    @EnvironmentObject private var model: PhoneModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showAdd = false
    @State private var showAbout = false

    var body: some View {
        TabView {
            NavigationStack {
                devices
                    .toolbar(.hidden, for: .navigationBar)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        brandBar
                    }
            }
            .tabItem { Label("Devices", systemImage: "square.grid.2x2") }

            NavigationStack {
                PhoneSettings()
                    .navigationTitle("Settings")
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .sheet(isPresented: $showAdd) {
            AddMachineSheet()
        }
        .sheet(item: starterMachine) { machine in
            StarterSheet(machine: machine)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshSystemAppearance() }
        }
        .sheet(isPresented: $showAbout) {
            AboutGuide()
        }
    }

    private var starterMachine: Binding<Machine?> {
        Binding(
            get: { model.offerStartersFor },
            set: { newValue in
                if newValue == nil, let machine = model.offerStartersFor {
                    model.addStarters(machine, offers: [])
                }
            }
        )
    }

    private var brandBar: some View {
        HStack(spacing: 7) {
            Button {
                showAbout = true
            } label: {
                HStack(spacing: 7) {
                    PhoneMark()
                        .frame(width: 22, height: 20)
                    Text("Fob")
                        .font(.system(size: 16, weight: .semibold))
                        .italic()
                }
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fob")
            .accessibilityHint("About and how to use Fob")
            Spacer(minLength: 12)
            Button { showAdd = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add Device")
        }
        .foregroundStyle(.white)
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .background {
            ZStack {
                PhoneBrand.gradient
                TopGradientFill()
            }
        }
        .background(PhoneStatusBarStyle())
    }

    @ViewBuilder
    private var devices: some View {
        if model.machines.isEmpty {
            empty
        } else {
            List {
                if let banner = model.banner, model.bannerAppliesToList {
                    Text(banner)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.machines) { machine in
                    NavigationLink {
                        MachineScreen(machineID: machine.id)
                    } label: {
                        HStack(spacing: 12) {
                            PhoneIcon(icon: machine.icon, size: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(machine.name)
                                Text(machine.host)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .contextMenu { machineMenu(machine) }
                }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            if let banner = model.banner {
                Text(banner)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            PhoneMark()
                .frame(width: 44, height: 40)
            Text("Fob")
                .font(.title2)
            PhoneBrand.gradient
                .frame(width: 72, height: 2)
            Text("The password is used once to install a login key and is not saved.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("Add Device") { showAdd = true }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func machineMenu(_ machine: Machine) -> some View {
        let index = model.machines.firstIndex(where: { $0.id == machine.id }) ?? 0
        Button("Move Up") { model.moveMachine(machine, by: -1) }
            .disabled(index == 0)
        Button("Move Down") { model.moveMachine(machine, by: 1) }
            .disabled(index == model.machines.count - 1)
    }
}

private struct MachineScreen: View {
    @EnvironmentObject private var model: PhoneModel
    var machineID: UUID
    @State private var pendingRun: CommandButton?
    @State private var editing: CommandButton?
    @State private var showAdd = false
    @State private var showSettings = false
    @State private var pendingRemove: CommandButton?

    private var machine: Machine? {
        model.machines.first { $0.id == machineID }
    }

    var body: some View {
        Group {
            if let machine {
                content(machine)
            } else {
                Color.clear
            }
        }
        .navigationTitle(machine?.name ?? "Fob")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.automatic, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    model.toggleButtonGrid(machineID)
                } label: {
                    Image(systemName: model.showsButtonGrid(machineID) ? "list.bullet" : "square.grid.2x2")
                }
                .accessibilityLabel(model.showsButtonGrid(machineID) ? "Show as a list" : "Show as a grid")
                .disabled(machine == nil || model.buttons(for: machine!).isEmpty)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings") { showSettings = true }
                    .disabled(machine == nil)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add Button")
                    .disabled(machine == nil)
            }
        }
        .sheet(isPresented: $showSettings) {
            if let machine {
                MachineSettingsSheet(machine: machine)
            }
        }
        .sheet(isPresented: $showAdd) {
            ButtonSheet(machineID: machineID, button: nil)
        }
        .sheet(item: $editing) { button in
            ButtonSheet(machineID: machineID, button: button)
        }
        .alert("Run \(pendingRun?.title ?? "command")?", isPresented: runPresented) {
            Button("Run") { if let pendingRun { model.run(pendingRun) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(pendingRun?.command ?? "")
        }
        .confirmationDialog("Remove \(pendingRemove?.title ?? "button")?", isPresented: removePresented, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let pendingRemove { model.deleteButton(pendingRemove.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes this button from Fob. The machine is left as it is.")
        }
        .sheet(item: $model.commandResult) { result in
            NavigationStack {
                ScrollView {
                    Text(result.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding()
                }
                .navigationTitle(result.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { model.commandResult = nil }
                    }
                }
            }
        }
    }

    private var runPresented: Binding<Bool> {
        Binding(get: { pendingRun != nil }, set: { if !$0 { pendingRun = nil } })
    }

    private var removePresented: Binding<Bool> {
        Binding(get: { pendingRemove != nil }, set: { if !$0 { pendingRemove = nil } })
    }

    @ViewBuilder
    private func content(_ machine: Machine) -> some View {
        let rows = model.buttons(for: machine)
        if model.showsButtonGrid(machine.id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    bannerBlock(machine)
                    Text("\(machine.user)@\(machine.host)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if rows.isEmpty {
                        Text("No buttons yet. Add one, such as Reboot or Uptime.")
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, button in
                                buttonRow(button, index: index, count: rows.count, machine: machine, inset: 10)
                                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                }
                .padding(16)
            }
        } else {
            buttonList(machine, rows: rows)
        }
    }

    @ViewBuilder
    private func bannerBlock(_ machine: Machine) -> some View {
        if let banner = model.banner {
            VStack(alignment: .leading, spacing: 8) {
                Text(banner)
                    .foregroundStyle(.secondary)
                if banner == ResultReading.sudoNeedsARule {
                    Text(ButtonRules.sudoRule(for: machine.user))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text("The password is not sent.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func buttonList(_ machine: Machine, rows: [CommandButton]) -> some View {
        List {
            if model.banner != nil {
                Section { bannerBlock(machine) }
            }
            Section {
                Text("\(machine.user)@\(machine.host)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if rows.isEmpty {
                Text("No buttons yet. Add one, such as Reboot or Uptime.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, button in
                buttonRow(button, index: index, count: rows.count, machine: machine)
            }
        }
    }

    private func buttonRow(_ button: CommandButton, index: Int, count: Int, machine: Machine, inset: CGFloat = 0) -> some View {
        let running = model.busyButtonIDs.contains(button.id)
        let busy = model.busyMachineIDs.contains(machine.id)
        return HStack(spacing: 8) {
            Button {
                if button.confirm {
                    pendingRun = button
                } else {
                    model.run(button)
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    PhoneGlyph(icon: button.icon, fallback: .terminal)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(statusTitle(button))
                                .font(.headline)
                                .foregroundStyle(.primary)
                            if running { ProgressView().controlSize(.small) }
                        }
                        Text(button.command)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(inset)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .disabled(busy)
            if running {
                Button("Stop") { model.stop(button) }
                    .buttonStyle(.bordered)
                    .padding(.trailing, inset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contextMenu {
            Button("Run") {
                if button.confirm { pendingRun = button } else { model.run(button) }
            }
            .disabled(busy)
            Button("Button Settings") { editing = button }
            Button("Move Up") { model.moveButton(button, by: -1) }
                .disabled(index == 0)
            Button("Move Down") { model.moveButton(button, by: 1) }
                .disabled(index == count - 1)
            Divider()
            Button("Remove", role: .destructive) { pendingRemove = button }
                .disabled(running)
        }
    }

    private func statusTitle(_ button: CommandButton) -> String {
        if model.sentButtonIDs.contains(button.id) { return "Sent" }
        if model.failedButtonIDs.contains(button.id) { return "Failed" }
        return button.title
    }
}

private struct PhoneHelp: View {
    var text: String
    @State private var shown = false

    var body: some View {
        Button {
            shown = true
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Help")
        .popover(isPresented: $shown, arrowEdge: .top) {
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .padding(12)
                .frame(maxWidth: 280)
                .presentationCompactAdaptation(.popover)
        }
    }
}

private struct AddMachineSheet: View {
    @EnvironmentObject private var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var nearby = NearbySSH()
    @State private var name = ""
    @State private var host = ""
    @State private var user = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    HStack {
                        TextField("Host", text: $host)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PhoneHelp(text: FobHelp.host)
                    }
                    HStack {
                        TextField("SSH user", text: $user)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PhoneHelp(text: FobHelp.sshUser)
                    }
                    SecureField("SSH password", text: $password)
                }
                Section {
                    Text("The password is used once to install a login key and is not saved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !nearby.machines.isEmpty {
                    Section {
                        HStack {
                            Text("Nearby")
                            PhoneHelp(text: FobHelp.nearby)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        ForEach(nearby.machines) { item in
                            Button {
                                if name.isEmpty { name = item.name }
                                host = item.host
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.name)
                                    Text(item.host).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if let banner = model.banner {
                    Section { Text(banner).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Add Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pair") {
                        model.pair(name: name, host: host, user: user, password: password)
                        password = ""
                    }
                    .disabled(model.isPairing || name.trimmingCharacters(in: .whitespaces).isEmpty || host.isEmpty || user.isEmpty || password.isEmpty)
                }
            }
            .onAppear { nearby.start() }
            .onDisappear { nearby.stop() }
            .onChange(of: model.machines.count) { _, _ in
                if model.offerStartersFor != nil { dismiss() }
            }
        }
    }
}

private struct StarterSheet: View {
    @EnvironmentObject private var model: PhoneModel
    var machine: Machine
    @State private var chosen: Set<String>

    init(machine: Machine) {
        self.machine = machine
        _chosen = State(initialValue: Set(ButtonRules.starterOffers.filter(\.startsOn).map(\.title)))
    }

    var body: some View {
        let showsRule = ButtonRules.starterOffers.contains { $0.needsSudoRule && chosen.contains($0.title) }
        NavigationStack {
            Form {
                Section {
                    Text("These run on \(machine.name). You can change them later.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    ForEach(ButtonRules.starterOffers) { offer in
                        Toggle(isOn: binding(offer.title)) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(offer.title)
                                    Text(offer.command).font(.caption).foregroundStyle(.secondary)
                                }
                                PhoneHelp(text: FobHelp.starter(offer))
                            }
                        }
                    }
                }
                if showsRule {
                    Section {
                        Text("Add this rule for \(machine.user) before those buttons will work: \(ButtonRules.sudoRule(for: machine.user))")
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("Add buttons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") { model.addStarters(machine, offers: []) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let offers = ButtonRules.starterOffers.filter { chosen.contains($0.title) }
                        model.addStarters(machine, offers: offers)
                    }
                }
            }
        }
    }

    private func binding(_ title: String) -> Binding<Bool> {
        Binding(get: { chosen.contains(title) }, set: { on in
            if on { chosen.insert(title) } else { chosen.remove(title) }
        })
    }
}

private struct ButtonSheet: View {
    @EnvironmentObject private var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    var machineID: UUID
    var button: CommandButton?
    @State private var title = ""
    @State private var command = ""
    @State private var confirm = true
    @State private var showResult = false
    @State private var timeout = "20"
    @State private var icon = FobIcon.terminal.rawValue
    @State private var showIcons = false
    @State private var askDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $title)
                    TextField("Command", text: $command, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        showIcons = true
                    } label: {
                        HStack(spacing: 12) {
                            PhoneGlyph(icon: icon, fallback: .terminal)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Icon")
                                Text(FobIcon.title(for: icon, fallback: .terminal))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if button == nil {
                        ForEach(ButtonRules.suggestions, id: \.title) { suggestion in
                            Button(suggestion.title) {
                                title = suggestion.title
                                command = suggestion.command
                            }
                        }
                    }
                }
                Section {
                    Toggle(isOn: $confirm) {
                        HStack(spacing: 4) {
                            Text("Ask before running")
                            PhoneHelp(text: FobHelp.askBeforeRunning)
                        }
                    }
                    Toggle(isOn: $showResult) {
                        HStack(spacing: 4) {
                            Text("Show the result")
                            PhoneHelp(text: FobHelp.showResult)
                        }
                    }
                    HStack {
                        TextField("Timeout seconds", text: $timeout)
                            .keyboardType(.numberPad)
                        PhoneHelp(text: FobHelp.commandTimeout)
                    }
                }
                if button != nil {
                    Section {
                        Button("Delete", role: .destructive) { askDelete = true }
                            .disabled(model.busyButtonIDs.contains(button?.id ?? UUID()))
                    }
                }
                if let banner = model.banner {
                    Section { Text(banner).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(button == nil ? "Add Button" : "Button Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear {
                confirm = model.settings.confirmNewButtons
                if let button {
                    title = button.title
                    command = button.command
                    confirm = button.confirm
                    showResult = button.showResult
                    timeout = String(button.timeoutSeconds)
                    icon = FobIcon.symbol(for: button.icon, fallback: .terminal)
                }
            }
            .sheet(isPresented: $showIcons) {
                PhoneIconPicker(selected: icon, fallback: .terminal) { picked in
                    icon = picked.rawValue
                    showIcons = false
                }
            }
            .confirmationDialog("Remove \(button?.title ?? "button")?", isPresented: $askDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let button { model.deleteButton(button.id) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes this button from Fob. The machine is left as it is.")
            }
        }
    }

    private func save() {
        let seconds = Int(timeout) ?? 0
        if let button {
            var copy = button
            copy.title = title
            copy.command = command
            copy.confirm = confirm
            copy.showResult = showResult
            copy.timeoutSeconds = seconds
            copy.icon = icon
            if model.updateButton(copy) { dismiss() }
        } else if model.addButton(
            machineID: machineID,
            title: title,
            command: command,
            confirm: confirm,
            showResult: showResult,
            timeout: seconds,
            icon: icon
        ) {
            dismiss()
        }
    }
}

private struct MachineSettingsSheet: View {
    @EnvironmentObject private var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    var machine: Machine
    @State private var name = ""
    @State private var host = ""
    @State private var user = ""
    @State private var port = "22"
    @State private var timeout = "8"
    @State private var icon = FobIcon.pc.rawValue
    @State private var showIcons = false
    @State private var password = ""
    @State private var showRemove = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    HStack {
                        TextField("Host", text: $host)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PhoneHelp(text: FobHelp.host)
                    }
                    HStack {
                        TextField("SSH user", text: $user)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PhoneHelp(text: FobHelp.sshUser)
                    }
                    HStack {
                        TextField("Port", text: $port).keyboardType(.numberPad)
                        PhoneHelp(text: FobHelp.sshPort)
                    }
                    HStack {
                        TextField("Connect timeout", text: $timeout).keyboardType(.numberPad)
                        PhoneHelp(text: FobHelp.connectTimeout)
                    }
                }
                Section {
                    HStack {
                        Text("Passwordless sudo")
                        PhoneHelp(text: FobHelp.sudoRule)
                    }
                    Text(ButtonRules.sudoRule(for: user))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy") {
                        UIPasteboard.general.string = ButtonRules.sudoRule(for: user)
                        copied = true
                    }
                    Text("The password is not sent.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button {
                        showIcons = true
                    } label: {
                        HStack(spacing: 12) {
                            PhoneGlyph(icon: icon, fallback: .pc)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Icon")
                                Text(FobIcon.title(for: icon, fallback: .pc))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    HStack {
                        Button("Test") { model.test(edited()) }
                        Spacer()
                        PhoneHelp(text: FobHelp.testConnection)
                    }
                    HStack {
                        Button("Trust host key") { model.trust(edited(), replaceExisting: false) }
                        Spacer()
                        PhoneHelp(text: FobHelp.trustHostKey)
                    }
                    HStack {
                        Button("Replace saved host key") { model.trust(edited(), replaceExisting: true) }
                        Spacer()
                        PhoneHelp(text: FobHelp.replaceHostKey)
                    }
                }
                .disabled(model.busyMachineIDs.contains(machine.id))
                Section {
                    SecureField("SSH password", text: $password)
                    HStack {
                        Button("Pair Again") {
                            model.pairAgain(edited(), password: password)
                            password = ""
                        }
                        .disabled(model.isPairing || password.isEmpty)
                        Spacer()
                        PhoneHelp(text: FobHelp.pairAgain)
                    }
                    Text("The password is used once to install a login key and is not saved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Delete", role: .destructive) { showRemove = true }
                        .disabled(model.busyMachineIDs.contains(machine.id))
                }
                if let banner = model.banner {
                    Section { Text(banner).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Machine Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.updateMachine(edited()) { dismiss() }
                    }
                }
            }
            .onAppear {
                name = machine.name
                host = machine.host
                user = machine.user
                port = String(machine.port)
                timeout = String(machine.connectTimeoutSeconds)
                icon = machine.icon
            }
            .sheet(isPresented: $showRemove) {
                RemoveMachineSheet(machine: edited()) { dismiss() }
            }
            .sheet(isPresented: $showIcons) {
                PhoneIconPicker(selected: icon, fallback: .pc) { picked in
                    icon = picked.rawValue
                    showIcons = false
                }
            }
        }
    }

    private func edited() -> Machine {
        var copy = machine
        copy.name = name
        copy.host = host
        copy.user = user
        copy.port = Int(port) ?? 0
        copy.connectTimeoutSeconds = Int(timeout) ?? 0
        copy.icon = FobIcon.symbol(for: icon, fallback: .pc)
        return copy
    }
}

private struct RemoveMachineSheet: View {
    @EnvironmentObject private var model: PhoneModel
    @Environment(\.dismiss) private var dismiss
    var machine: Machine
    var onRemoved: () -> Void
    @State private var revoke = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Removes it from Fob. The login key stays on the machine unless you also remove it below.")
                }
                Section {
                    Toggle(isOn: $revoke) {
                        HStack(spacing: 4) {
                            Text("Also remove the login key from the machine")
                            PhoneHelp(text: FobHelp.removeLoginKey(on: "iPhone"))
                        }
                    }
                }
            }
            .navigationTitle("Remove \(machine.name)?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Remove", role: .destructive) {
                        model.removeMachine(machine, revokeKey: revoke)
                        dismiss()
                        onRemoved()
                    }
                }
            }
        }
    }
}

private struct PhoneSettings: View {
    @EnvironmentObject private var model: PhoneModel
    @State private var exportURL: URL?
    @State private var showImporter = false
    @State private var pendingImport: Data?
    @State private var showImportChoice = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Appearance")
                    PhoneHelp(text: FobHelp.appearance)
                    Spacer()
                }
                Picker("Appearance", selection: appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Toggle(isOn: confirmNew) {
                    HStack(spacing: 4) {
                        Text("New buttons ask before running")
                        PhoneHelp(text: FobHelp.newButtonsAsk)
                    }
                }
            } header: {
                Text("App")
            }
            Section {
                HStack {
                    Button("Export machines") { export() }
                    Spacer()
                    PhoneHelp(text: FobHelp.exportList(on: "iPhone"))
                }
                HStack {
                    Button("Import machines") { showImporter = true }
                    Spacer()
                    PhoneHelp(text: FobHelp.importList(on: "iPhone"))
                }
                if let transferMessage = model.transferMessage {
                    Text(transferMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Transfer")
            }
            Section {
                Text("The phone keeps its own machines and its own login key. A password is used once and is not saved. Keep Fob open while a command is running.")
                Text("Updates come from Shrimpweb Repo in AltStore or SideStore.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .sheet(item: exportItem) { item in
            ShareLink(item: item.url) { Text("Share Fob.json") }
                .padding()
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                pendingImport = data
                showImportChoice = true
            }
        }
        .confirmationDialog("Import machines?", isPresented: $showImportChoice, titleVisibility: .visible) {
            Button("Replace the list") { apply(.replace) }
            Button("Add to the list") { apply(.add) }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Add skips a machine with the same host, user, and port. The login key stays on this iPhone.")
        }
    }

    private var appearance: Binding<AppAppearance> {
        Binding(get: { model.settings.appearance }, set: { model.setAppearance($0) })
    }

    private var confirmNew: Binding<Bool> {
        Binding(get: { model.settings.confirmNewButtons }, set: { model.setConfirmNewButtons($0) })
    }

    private var exportItem: Binding<ExportFile?> {
        Binding(get: { exportURL.map(ExportFile.init) }, set: { exportURL = $0?.url })
    }

    private func export() {
        exportURL = try? model.exportFile()
    }

    private func apply(_ mode: ImportMode) {
        guard let pendingImport else { return }
        model.importPortable(pendingImport, mode: mode)
        self.pendingImport = nil
    }
}

private struct ExportFile: Identifiable {
    var id: String { url.path }
    var url: URL
}

private struct TopGradientFill: UIViewRepresentable {
    func makeUIView(context: Context) -> Fill { Fill() }
    func updateUIView(_ uiView: Fill, context: Context) {}

    final class Fill: UIView {
        private let gradient = CAGradientLayer()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            gradient.colors = [
                UIColor(red: 0x85 / 255, green: 0x59 / 255, blue: 0xA5 / 255, alpha: 1).cgColor,
                UIColor(red: 0x59 / 255, green: 0xA5 / 255, blue: 0x9A / 255, alpha: 1).cgColor
            ]
            gradient.locations = [0.10, 0.90]
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
            layer.addSublayer(gradient)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            var ancestor = superview
            var steps = 0
            while let view = ancestor, steps < 6 {
                view.clipsToBounds = false
                ancestor = view.superview
                steps += 1
            }
            let top = window?.safeAreaInsets.top ?? 0
            gradient.frame = CGRect(x: 0, y: -top, width: bounds.width, height: bounds.height + top)
        }
    }
}

private struct PhoneStatusBarStyle: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            navigationController?.navigationBar.barStyle = .black
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            navigationController?.navigationBar.barStyle = .default
        }
    }
}

private enum PhoneBrand {
    static let purple = Color(red: 0x85 / 255, green: 0x59 / 255, blue: 0xA5 / 255)
    static let teal = Color(red: 0x59 / 255, green: 0xA5 / 255, blue: 0x9A / 255)
    static var gradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: purple, location: 0.10),
                .init(color: teal, location: 0.90)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

private struct PhoneMark: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            var mark = Path()
            let radius = side * 0.44
            let outer = radius * 0.30
            mark.addPath(hexagon(center: center, radius: radius, corner: outer))
            let inner = outer - radius * 0.173
            let pitch = radius * 0.67
            for row in 0..<2 {
                for column in 0..<2 {
                    let point = CGPoint(
                        x: center.x + (CGFloat(column) - 0.5) * pitch,
                        y: center.y + (CGFloat(row) - 0.5) * pitch
                    )
                    mark.addEllipse(in: CGRect(x: point.x - outer, y: point.y - outer, width: outer * 2, height: outer * 2))
                    mark.addEllipse(in: CGRect(x: point.x - inner, y: point.y - inner, width: inner * 2, height: inner * 2))
                }
            }
            context.fill(mark, with: .foreground, style: FillStyle(eoFill: true))
        }
    }

    private func hexagon(center: CGPoint, radius: CGFloat, corner: CGFloat) -> Path {
        var points: [CGPoint] = []
        for index in 0..<6 {
            let angle = (CGFloat(index) * 60 - 90) * .pi / 180
            points.append(CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
        }
        var path = Path()
        for index in 0..<6 {
            let current = points[index]
            let next = points[(index + 1) % 6]
            let previous = points[(index + 5) % 6]
            let toPrev = CGPoint(x: previous.x - current.x, y: previous.y - current.y)
            let toNext = CGPoint(x: next.x - current.x, y: next.y - current.y)
            let prevLen = hypot(toPrev.x, toPrev.y)
            let nextLen = hypot(toNext.x, toNext.y)
            let start = CGPoint(x: current.x + toPrev.x / prevLen * corner, y: current.y + toPrev.y / prevLen * corner)
            let end = CGPoint(x: current.x + toNext.x / nextLen * corner, y: current.y + toNext.y / nextLen * corner)
            if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }
}

private struct PhoneGlyph: View {
    var icon: String
    var size: CGFloat = 18
    var fallback: FobIcon = .terminal

    var body: some View {
        let resolved = FobIcon.resolve(icon, fallback: fallback)
        Group {
            if resolved == .linux {
                LinuxMark()
            } else if resolved == .windows {
                WindowsMark()
            } else {
                Image(systemName: resolved.rawValue)
                    .font(.system(size: size))
            }
        }
        .frame(width: size + 8, height: size + 8)
        .accessibilityHidden(true)
    }
}

private struct PhoneIconPicker: View {
    var selected: String
    var fallback: FobIcon
    var onPick: (FobIcon) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(FobIcon.Group.allCases, id: \.self) { group in
                        Text(group.rawValue)
                            .font(.headline)
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(FobIcon.allCases.filter { $0.group == group }) { icon in
                                Button {
                                    onPick(icon)
                                } label: {
                                    VStack(spacing: 4) {
                                        PhoneGlyph(icon: icon.rawValue, size: 18, fallback: fallback)
                                        Text(icon.title)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        icon == FobIcon.resolve(selected, fallback: fallback) ? Color.primary.opacity(0.08) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 8)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

private struct PhoneIcon: View {
    var icon: String
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.38, style: .continuous)
                .fill(PhoneBrand.gradient.opacity(0.18))
            PhoneGlyph(icon: icon, size: size, fallback: .pc)
        }
        .frame(width: size + 16, height: size + 16)
    }
}

private struct WindowsMark: View {
    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 1) { pane; pane }
            HStack(spacing: 1) { pane; pane }
        }
        .padding(1)
    }

    private var pane: some View {
        RoundedRectangle(cornerRadius: 1, style: .continuous)
    }
}

private struct LinuxMark: View {
    var body: some View {
        Canvas { context, size in
            var body = Path()
            body.addEllipse(in: CGRect(x: size.width * 0.18, y: size.height * 0.34, width: size.width * 0.64, height: size.height * 0.6))
            var head = Path()
            head.addEllipse(in: CGRect(x: size.width * 0.26, y: size.height * 0.04, width: size.width * 0.48, height: size.height * 0.48))
            var beak = Path()
            beak.addEllipse(in: CGRect(x: size.width * 0.64, y: size.height * 0.2, width: size.width * 0.24, height: size.height * 0.14))
            context.fill(body, with: .foreground)
            context.fill(head, with: .foreground)
            context.fill(beak, with: .foreground)
        }
    }
}

extension PhoneModel {
    var bannerAppliesToList: Bool {
        banner != nil
    }
}
