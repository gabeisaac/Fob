import AppKit
import SwiftUI
import UniformTypeIdentifiers
import FobCore

struct FobGlyph: View {
    var icon: String
    var size: CGFloat = 16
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

struct FobIconPicker: View {
    var selected: String
    var fallback: FobIcon
    var onPick: (FobIcon) -> Void

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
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
                                    FobGlyph(icon: icon.rawValue, size: 18, fallback: fallback)
                                        .frame(height: 26)
                                    Text(icon.title)
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(icon == FobIcon.resolve(selected, fallback: fallback)
                                              ? Color.accentColor.opacity(0.18)
                                              : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                            .help(icon.title)
                        }
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 440, height: 420)
    }
}

struct AppSettingsSheet: View {
    @EnvironmentObject private var model: FobModel
    @EnvironmentObject private var updater: MacUpdater
    @Environment(\.dismiss) private var dismiss
    @State private var transferMessage: String?
    @State private var pendingImport: Data?
    @State private var showImportChoice = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings").font(.title2)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            Form {
                Section {
                    Picker("Appearance", selection: appearance) {
                        ForEach(AppAppearance.allCases, id: \.self) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("New buttons ask before running", isOn: confirmNew)
                    Text("Starts each new button with Ask before running turned on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Menu bar machine", selection: menuMachine) {
                        Text("First machine").tag("")
                        ForEach(model.machines) { machine in
                            Text(machine.name).tag(machine.id.uuidString)
                        }
                    }
                    Text("The menu bar shows this machine's buttons. Closing the window leaves Fob running there.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Check for Updates") { updater.checkFromSettings() }
                        .disabled(updater.isBusy)
                    Text("Looks on GitHub for a newer Mac release. When one is available, Update appears in the toolbar.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if updater.phase != .idle, !updater.status.isEmpty {
                        Text(updater.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let version = updater.availableVersion {
                        Text("Fob \(version) is available. Update is in the toolbar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !updater.status.isEmpty {
                        Text(updater.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("App")
                }
                Section {
                    Button("Export machines") { exportList() }
                    Button("Import machines") { importList() }
                    Text("Saves machines and buttons. The login key stays on this Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let transferMessage {
                        Text(transferMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("Transfer")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 460, height: 600)
        .confirmationDialog("Import machines?", isPresented: $showImportChoice, titleVisibility: .visible) {
            Button("Replace the list") { applyImport(.replace) }
            Button("Add to the list") { applyImport(.add) }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Add skips a machine with the same host, user, and port. The login key stays on this Mac.")
        }
    }

    private var appearance: Binding<AppAppearance> {
        Binding(
            get: { model.settings.appearance },
            set: { model.setAppearance($0) }
        )
    }

    private var confirmNew: Binding<Bool> {
        Binding(
            get: { model.settings.confirmNewButtons },
            set: { model.setConfirmNewButtons($0) }
        )
    }

    private var menuMachine: Binding<String> {
        Binding(
            get: {
                guard let id = model.settings.menuBarMachineID,
                      model.machines.contains(where: { $0.id == id }) else { return "" }
                return id.uuidString
            },
            set: { value in
                model.setMenuBarMachine(value.isEmpty ? nil : UUID(uuidString: value))
            }
        )
    }

    private func exportList() {
        let panel = NSSavePanel()
        panel.title = "Export machines"
        panel.nameFieldStringValue = "Fob.json"
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    try model.exportData().write(to: url)
                    transferMessage = "Saved the machines and buttons. The login key stays on this Mac."
                } catch {
                    transferMessage = "Couldn't export the machines."
                }
            }
        }
    }

    private func importList() {
        let panel = NSOpenPanel()
        panel.title = "Import machines"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    pendingImport = try Data(contentsOf: url)
                    showImportChoice = true
                } catch {
                    transferMessage = "Couldn't read that file."
                }
            }
        }
    }

    private func applyImport(_ mode: ImportMode) {
        guard let pendingImport else { return }
        do {
            try model.importPortable(pendingImport, mode: mode)
            transferMessage = "Imported. Pair again if this Mac does not have the login key yet."
        } catch let error as PortableCopyError {
            transferMessage = error.description
        } catch {
            transferMessage = PortableCopyError.unreadable.description
        }
        self.pendingImport = nil
    }
}

struct ResultPopup: View {
    var result: CommandResult
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(result.title).font(.title2)
            Text(result.machineName)
                .font(.callout)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(result.text)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
            HStack {
                Button(copied ? "Copied" : "Copy") { copy() }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 420)
    }

    private func copy() {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(result.text, forType: .string)
        copied = true
    }
}

private struct WindowsMark: View {
    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 1) {
                pane
                pane
            }
            HStack(spacing: 1) {
                pane
                pane
            }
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
            body.addEllipse(in: CGRect(
                x: size.width * 0.18,
                y: size.height * 0.34,
                width: size.width * 0.64,
                height: size.height * 0.6
            ))
            var head = Path()
            head.addEllipse(in: CGRect(
                x: size.width * 0.26,
                y: size.height * 0.04,
                width: size.width * 0.48,
                height: size.height * 0.48
            ))
            var beak = Path()
            beak.addEllipse(in: CGRect(
                x: size.width * 0.64,
                y: size.height * 0.2,
                width: size.width * 0.24,
                height: size.height * 0.14
            ))
            context.fill(body, with: .foreground)
            context.fill(head, with: .foreground)
            context.fill(beak, with: .foreground)
        }
    }
}
