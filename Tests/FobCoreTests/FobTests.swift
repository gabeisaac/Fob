import CryptoKit
import Foundation
import Testing
@testable import FobCore

struct FobTests {
    @Test func pairingInstallsAKeyAndForgetsThePassword() async {
        let machine = sampleMachine()
        let ssh = MockSSH([
            SSHResult(exitCode: 0, stdout: "", stderr: ""),
            SSHResult(exitCode: 0, stdout: "ok\n", stderr: "")
        ])
        let report = await FobEngine(ssh: ssh).pair(
            machine: machine,
            publicKeyLine: samplePublicKey,
            privateKeyPath: "/tmp/Fob/id_ed25519",
            password: "one-time-secret"
        )
        let calls = await ssh.recordedCalls()
        #expect(report.succeeded)
        #expect(report.message == FobCopy.paired)
        #expect(report.sshKeyPath == "/tmp/Fob/id_ed25519")
        #expect(calls[0].arguments.contains("PubkeyAuthentication=no"))
        #expect(calls[0].remoteCommand.contains(samplePublicKey))
        #expect(!calls[0].arguments.contains { $0.contains("one-time-secret") })
        #expect(calls[1].arguments.contains("-i"))
        #expect(calls[1].arguments.contains("/tmp/Fob/id_ed25519"))
        #expect(calls[1].remoteCommand == "echo ok")
        #expect(await ssh.passwordWasLeaked() == false)
    }

    @Test func aRejectedPasswordIsNotSaved() async {
        let ssh = MockSSH([
            SSHResult(exitCode: 255, stdout: "", stderr: "Permission denied (password).\n")
        ])
        let report = await FobEngine(ssh: ssh).pair(
            machine: sampleMachine(),
            publicKeyLine: samplePublicKey,
            privateKeyPath: "/tmp/Fob/id_ed25519",
            password: "wrong-secret"
        )
        #expect(!report.succeeded)
        #expect(report.message == FobCopy.rejectedPassword)
        #expect(report.sshKeyPath == nil)
        #expect(await ssh.passwordWasLeaked() == false)
    }

    @Test func aBadHostNeverCallsSSH() async {
        var machine = sampleMachine()
        machine.host = "bridge.example;id"
        let ssh = MockSSH([])
        let report = await FobEngine(ssh: ssh).run(
            button: sampleButton(machine: machine),
            machine: machine,
            keyPath: "/tmp/Fob/id_ed25519"
        )
        #expect(report.message == InputError.host.description)
        #expect(await ssh.recordedCalls().isEmpty)
    }

    @Test func aButtonRunsAsOneRemoteArgument() async {
        let machine = sampleMachine()
        let ssh = MockSSH([
            SSHResult(exitCode: 0, stdout: " 12:00:00 up 3 days\n", stderr: "")
        ])
        var button = sampleButton(machine: machine, title: "Uptime", command: "uptime")
        button.confirm = false
        let report = await FobEngine(ssh: ssh).run(button: button, machine: machine, keyPath: "/tmp/Fob/id_ed25519")
        let calls = await ssh.recordedCalls()
        #expect(report.succeeded)
        #expect(report.message.contains("up 3 days"))
        #expect(calls[0].remoteCommand == "uptime")
        #expect(calls[0].arguments.contains("BatchMode=yes"))
        #expect(!calls[0].arguments.contains("-p"))
    }

    @Test func aClosedRestartCountsAsSent() {
        let result = SSHResult(exitCode: 255, stdout: "", stderr: "Connection closed by remote host\n")
        let reading = ResultReading.message(command: "sudo -n reboot", result: result)
        #expect(reading.succeeded)
        #expect(reading.message == ResultReading.sentAndClosed)
    }

    @Test func sudoWithoutARuleSaysSo() {
        let result = SSHResult(exitCode: 1, stdout: "", stderr: "sudo: a password is required\n")
        let reading = ResultReading.message(command: "sudo -n reboot", result: result)
        #expect(!reading.succeeded)
        #expect(reading.message == ResultReading.sudoNeedsARule)
    }

    @Test func askBeforeRunningStartsOn() {
        let machine = sampleMachine()
        let button = CommandButton(machineID: machine.id, title: "Reboot", command: "sudo -n reboot")
        #expect(button.confirm)
        #expect(ButtonRules.shouldConfirm(button))
        var quiet = button
        quiet.confirm = false
        #expect(!ButtonRules.shouldConfirm(quiet))
    }

    @Test func anEmptyCommandIsRefused() throws {
        let machine = sampleMachine()
        #expect(throws: InputError.command) {
            try CommandBuilder.run(machine: machine, keyPath: "/tmp/Fob/id_ed25519", remote: "   ")
        }
        var port = machine
        port.port = 2222
        let command = try CommandBuilder.run(machine: port, keyPath: "/tmp/Fob/id_ed25519", remote: "uptime")
        #expect(command.arguments.contains("-p"))
        #expect(command.arguments.contains("2222"))
        #expect(command.remoteCommand == "uptime")
    }

    @Test func trustAcceptsANewHostKey() async {
        let machine = sampleMachine()
        let ssh = MockSSH([
            SSHResult(exitCode: 0, stdout: "", stderr: ""),
            SSHResult(exitCode: 0, stdout: "ok\n", stderr: "")
        ])
        let report = await FobEngine(ssh: ssh).trust(
            machine: machine,
            keyPath: "/tmp/Fob/id_ed25519",
            replaceExisting: true
        )
        let calls = await ssh.recordedCalls()
        #expect(report.succeeded)
        #expect(calls[0].launchPath.hasSuffix("ssh-keygen"))
        #expect(calls[0].arguments == ["-R", "bridge.example"])
        #expect(calls[1].arguments.contains("StrictHostKeyChecking=accept-new"))
    }

    @Test func buttonsStayWithTheirMachine() {
        let home = sampleMachine()
        let other = sampleMachine(name: "Other", host: "other.example")
        let reboot = CommandButton(machineID: home.id, title: "Reboot", command: "sudo -n reboot", order: 1)
        let uptime = CommandButton(machineID: home.id, title: "Uptime", command: "uptime", order: 0)
        let disk = CommandButton(machineID: other.id, title: "Disk", command: "df -h", order: 0)
        let shown = ButtonRules.buttons(for: home.id, in: [reboot, disk, uptime])
        #expect(shown.map(\.title) == ["Uptime", "Reboot"])
    }

    @Test func theStoreRoundTripsAndKeepsOlderDefaults() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Fob-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = Store(directory: directory)
        let machine = sampleMachine()
        let button = sampleButton(machine: machine, title: "Reboot", command: "sudo -n reboot")
        try store.save(PersistedState(machines: [machine], buttons: [button], sshKeyPath: "/tmp/Fob/id_ed25519"))
        #expect(store.load() == PersistedState(machines: [machine], buttons: [button], sshKeyPath: "/tmp/Fob/id_ed25519"))

        let older = """
        {"buttons":[{"command":"uptime","machineID":"\(machine.id.uuidString)","title":"Uptime"}],"machines":[{"host":"bridge.example","name":"Homelab","user":"wake"}]}
        """
        try older.write(to: store.fileURL, atomically: true, encoding: .utf8)
        let loaded = store.load()
        #expect(loaded.sshKeyPath.isEmpty)
        #expect(loaded.buttons[0].confirm)
        #expect(!loaded.buttons[0].showResult)
        #expect(loaded.buttons[0].timeoutSeconds == 20)
        #expect(loaded.buttons[0].icon == FobIcon.terminal.rawValue)
        #expect(loaded.machines[0].port == 22)
        #expect(loaded.machines[0].icon == FobIcon.pc.rawValue)
        #expect(loaded.settings.appearance == .system)
        #expect(loaded.settings.confirmNewButtons)
        #expect(loaded.settings.menuBarMachineID == nil)
    }

    @Test func diskUptimeAndWhoLeadWithAPlainLine() {
        let disk = """
        Filesystem      Size  Used Avail Use% Mounted on
        /dev/disk1s1   200G   80G  42G  66% /
        """
        let diskReading = ResultReading.message(
            command: "df -h",
            result: SSHResult(exitCode: 0, stdout: disk, stderr: "")
        )
        #expect(diskReading.succeeded)
        #expect(diskReading.message.hasPrefix("42 GB free"))
        #expect(diskReading.message.contains("/dev/disk1s1"))

        let up = ResultReading.message(
            command: "uptime",
            result: SSHResult(exitCode: 0, stdout: " 12:00:00 up 3 days,  2:14,  1 user,  load average: 0.00\n", stderr: "")
        )
        #expect(up.message.hasPrefix("Up 3 days"))

        let who = ResultReading.message(
            command: "who",
            result: SSHResult(exitCode: 0, stdout: "gabe console Dec 2\n", stderr: "")
        )
        #expect(who.message.hasPrefix("1 person logged in"))
        #expect(who.message.contains("gabe console"))

        let nobody = ResultReading.message(
            command: "who",
            result: SSHResult(exitCode: 0, stdout: "", stderr: "")
        )
        #expect(nobody.message == "Nobody is logged in")
    }

    @Test func theSudoRuleNamesTheAccount() {
        #expect(ButtonRules.sudoRule(for: "gabe") == "gabe ALL=(ALL) NOPASSWD: /sbin/reboot, /sbin/poweroff")
        #expect(ButtonRules.starterOffers.first { $0.title == "Reboot" }?.startsOn == false)
        #expect(ButtonRules.starterOffers.first { $0.title == "Disk" }?.startsOn == true)
    }

    @Test func aLongResultStaysWhole() {
        let output = String(repeating: "a", count: 300)
        let reading = ResultReading.message(
            command: "printf",
            result: SSHResult(exitCode: 0, stdout: output + "\n", stderr: "")
        )
        #expect(reading.message == output)
    }

    @Test func exportLeavesOutTheKeyAndTheResult() throws {
        let machine = sampleMachine()
        var button = sampleButton(machine: machine, title: "Uptime", command: "uptime")
        button.lastResult = "secret-output"
        let data = try PortableTransfer.data(machines: [machine], buttons: [button])
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("secret-output"))
        #expect(!text.contains("sshKeyPath"))
        #expect(!text.contains("PRIVATE KEY"))
        #expect(text.contains("uptime"))
        #expect(text.contains(machine.host))
    }

    @Test func importRefusesAPrivateKey() {
        let file = Data("-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n".utf8)
        #expect(throws: PortableCopyError.containsKey) {
            try PortableTransfer.load(file)
        }
    }

    @Test func importKeepsTheKeyAndSkipsADuplicateMachine() throws {
        let home = sampleMachine()
        let existing = CommandButton(machineID: home.id, title: "Uptime", command: "uptime", showResult: true)
        var settings = AppSettings()
        settings.appearance = .dark
        let state = PersistedState(
            machines: [home],
            buttons: [existing],
            sshKeyPath: "/tmp/Fob/id_ed25519",
            settings: settings
        )
        var duplicate = home
        duplicate.id = UUID()
        duplicate.name = "Renamed"
        let other = sampleMachine(name: "Other", host: "other.example")
        var carried = CommandButton(machineID: other.id, title: "Disk", command: "df -h")
        carried.lastResult = "old output"
        let copy = PortableCopy(machines: [duplicate, other], buttons: [carried])

        let added = PortableTransfer.apply(copy, to: state, mode: .add)
        #expect(added.sshKeyPath == "/tmp/Fob/id_ed25519")
        #expect(added.settings.appearance == .dark)
        #expect(added.machines.map(\.name) == ["Homelab", "Other"])
        #expect(added.buttons.map(\.title) == ["Uptime", "Disk"])
        #expect(added.buttons.last?.lastResult == "")

        let replaced = PortableTransfer.apply(copy, to: state, mode: .replace)
        #expect(replaced.sshKeyPath == "/tmp/Fob/id_ed25519")
        #expect(replaced.settings == settings)
        #expect(replaced.machines.map(\.name) == ["Renamed", "Other"])
        #expect(!replaced.buttons.contains { $0.title == "Uptime" })
    }

    @Test func revokingALoginKeyRemovesOnlyThatLine() async {
        let machine = sampleMachine()
        let ssh = MockSSH([SSHResult(exitCode: 0, stdout: "", stderr: "")])
        let report = await FobEngine(ssh: ssh).revokeLoginKey(
            machine: machine,
            keyPath: "/tmp/Fob/id_ed25519",
            publicKeyLine: samplePublicKey
        )
        let calls = await ssh.recordedCalls()
        #expect(report.succeeded)
        #expect(report.message == "Removed the login key from Homelab.")
        #expect(calls.count == 1)
        #expect(calls[0].arguments.contains("-i"))
        #expect(calls[0].arguments.contains("/tmp/Fob/id_ed25519"))
        #expect(calls[0].arguments.contains("BatchMode=yes"))
        let remote = calls[0].remoteCommand
        #expect(remote.contains("grep -vxF"))
        #expect(remote.contains(samplePublicKey))
        #expect(remote.contains("$HOME/.ssh/authorized_keys"))
        #expect(!remote.contains("rm "))
        #expect(!calls[0].arguments.contains { $0.localizedCaseInsensitiveContains("password") })
    }

    @Test func aRevokeThatCannotLogInLeavesTheKey() async {
        let ssh = MockSSH([
            SSHResult(exitCode: 255, stdout: "", stderr: "Permission denied (publickey).\n")
        ])
        let report = await FobEngine(ssh: ssh).revokeLoginKey(
            machine: sampleMachine(),
            keyPath: "/tmp/Fob/id_ed25519",
            publicKeyLine: samplePublicKey
        )
        #expect(!report.succeeded)
        #expect(report.message == SSHFailureFormatting.permissionDenied)
    }

    @Test func revokeRefusesAKeyItWouldNotInstall() async {
        let ssh = MockSSH([])
        let report = await FobEngine(ssh: ssh).revokeLoginKey(
            machine: sampleMachine(),
            keyPath: "/tmp/Fob/id_ed25519",
            publicKeyLine: "not a key"
        )
        #expect(!report.succeeded)
        #expect(report.message == InputError.publicKey.description)
        #expect(await ssh.recordedCalls().isEmpty)
    }

    @Test func anUpdateCheckIsDueOnceEachDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 0, minute: 1))!
        #expect(UpdateSchedule.isDue(lastCheck: nil, now: morning, calendar: calendar))
        #expect(!UpdateSchedule.isDue(lastCheck: morning, now: evening, calendar: calendar))
        #expect(UpdateSchedule.isDue(lastCheck: evening, now: nextDay, calendar: calendar))
    }

    @Test func theSameVersionIsNotNewer() {
        #expect(!AppUpdate.isNewer("1.0.0", than: "1.0"))
        #expect(!AppUpdate.isNewer("1.0", than: "1.0.0"))
        #expect(AppUpdate.sameVersion("v1.0.0", "1.0"))
    }

    @Test func aLaterVersionIsNewer() {
        #expect(AppUpdate.isNewer("1.0.1", than: "1.0.0"))
        #expect(AppUpdate.isNewer("1.10", than: "1.2"))
        #expect(!AppUpdate.isNewer("1.2", than: "1.10"))
        #expect(!AppUpdate.isNewer("not-a-version", than: "1.0"))
    }

    @Test func aStableMacReleaseIsAccepted() throws {
        let release = try AppUpdate.macRelease(from: Data(fobReleaseJSON.utf8))
        #expect(release.version == "1.0.1")
        #expect(release.assetURL.absoluteString == "https://github.com/gabeisaac/Fob/releases/download/1.0.1/Fob-mac.zip")
    }

    @Test func aPrereleaseOrForeignDownloadIsRefused() {
        #expect(throws: AppUpdateError.noRelease) {
            try AppUpdate.macRelease(from: Data(fobReleaseJSON.replacingOccurrences(of: "\"prerelease\": false", with: "\"prerelease\": true").utf8))
        }
        let foreign = fobReleaseJSON.replacingOccurrences(
            of: "https://github.com/gabeisaac/Fob/releases/download/1.0.1/Fob-mac.zip",
            with: "https://example.com/Fob-mac.zip"
        )
        #expect(throws: AppUpdateError.noRelease) {
            try AppUpdate.macRelease(from: Data(foreign.utf8))
        }
    }

    @Test func anEd25519KeyRoundTrips() throws {
        let key = Curve25519.Signing.PrivateKey()
        let pem = Ed25519OpenSSH.privateKeyPEM(key, comment: "fob")
        let parsed = try Ed25519OpenSSH.privateKey(fromPEM: pem)
        #expect(parsed.rawRepresentation == key.rawRepresentation)
        #expect(KeyMaterial.isInstallablePublicKey(Ed25519OpenSSH.publicKeyLine(key, comment: "fob")))
    }
}

private let fobReleaseJSON = """
{
  "tag_name": "1.0.1",
  "draft": false,
  "prerelease": false,
  "assets": [
    {
      "name": "notes.txt",
      "browser_download_url": "https://github.com/gabeisaac/Fob/releases/download/1.0.1/notes.txt"
    },
    {
      "name": "Fob-mac.zip",
      "browser_download_url": "https://github.com/gabeisaac/Fob/releases/download/1.0.1/Fob-mac.zip"
    }
  ]
}
"""
