import AppKit
import SwiftUI
import FobCore

@main
struct FobApp: App {
    @NSApplicationDelegateAdaptor(FobDelegate.self) private var delegate
    @StateObject private var model = FobModel()
    @StateObject private var updater = MacUpdater()

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environmentObject(model)
                .environmentObject(updater)
                .onAppear { updater.startAutomaticChecks() }
                .frame(minWidth: 780, minHeight: 520)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Machine") { model.showAddMachine = true }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.showAppSettings = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarMenu()
                .environmentObject(model)
        } label: {
            Image(nsImage: KeyFobArtwork.menuBarImage())
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuBarMenu: View {
    @EnvironmentObject private var model: FobModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let machine = model.menuBarMachine {
            Text(machine.name)
            let rows = model.buttons(for: machine)
            if rows.isEmpty {
                Text("No buttons yet")
            }
            ForEach(rows) { button in
                if model.busyButtonIDs.contains(button.id) {
                    Button("Stop") { model.stop(button) }
                } else {
                    Button {
                        run(button)
                    } label: {
                        Label(menuTitle(button), systemImage: FobIcon.resolve(button.icon, fallback: .terminal).menuSymbol)
                    }
                    .disabled(model.busyMachineIDs.contains(machine.id))
                }
            }
        } else {
            Text("No machines yet")
        }
        Divider()
        Button("Open Fob") { showMainWindow() }
        Button("Settings") {
            showMainWindow()
            model.showAppSettings = true
        }
        Divider()
        Button("Quit Fob") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func menuTitle(_ button: CommandButton) -> String {
        if model.sentButtonIDs.contains(button.id) { return "Sent" }
        if model.failedButtonIDs.contains(button.id) { return "Failed" }
        return button.title
    }

    private func run(_ button: CommandButton) {
        if button.confirm {
            let alert = NSAlert()
            alert.messageText = "Run \(button.title)?"
            alert.informativeText = button.command
            alert.addButton(withTitle: "Run")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        model.run(button)
    }

    private func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        openWindow(id: "main")
    }
}

enum LaunchRequest {
    static var showSettings = ProcessInfo.processInfo.arguments.contains("--show-settings")
}

final class FobDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            sender.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        return true
    }
}
