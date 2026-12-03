import Foundation

public struct Machine: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var host: String
    public var user: String
    public var port: Int
    public var connectTimeoutSeconds: Int
    public var icon: String

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        user: String,
        port: Int = 22,
        connectTimeoutSeconds: Int = 8,
        icon: String = MachineIcon.pc.rawValue
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.user = user
        self.port = port
        self.connectTimeoutSeconds = connectTimeoutSeconds
        self.icon = icon
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        host = try container.decodeIfPresent(String.self, forKey: .host) ?? ""
        user = try container.decodeIfPresent(String.self, forKey: .user) ?? ""
        port = try container.decodeIfPresent(Int.self, forKey: .port) ?? 22
        connectTimeoutSeconds = try container.decodeIfPresent(Int.self, forKey: .connectTimeoutSeconds) ?? 8
        icon = try container.decodeIfPresent(String.self, forKey: .icon) ?? MachineIcon.pc.rawValue
    }
}

public enum MachineIcon: String, Codable, CaseIterable, Sendable {
    case pc = "desktopcomputer"
    case laptop = "laptopcomputer"
    case mac = "apple.logo"
    case linux = "fob.linux"
    case windows = "fob.windows"
    case macMini = "macmini"
    case server = "server.rack"
    case display = "display"
    case phone = "iphone"
    case tablet = "ipad"
    case terminal = "terminal"
    case drive = "externaldrive"
    case board = "cpu"
    case network = "network"

    public var title: String {
        switch self {
        case .pc: return "PC"
        case .laptop: return "Laptop"
        case .mac: return "macOS"
        case .linux: return "Linux"
        case .windows: return "Windows"
        case .macMini: return "Mac mini"
        case .server: return "Server"
        case .display: return "Display"
        case .phone: return "iPhone"
        case .tablet: return "iPad"
        case .terminal: return "Terminal"
        case .drive: return "Drive"
        case .board: return "Board"
        case .network: return "Network"
        }
    }

    public static func resolved(_ stored: String) -> MachineIcon {
        MachineIcon(rawValue: stored) ?? .pc
    }
}

public struct CommandButton: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var machineID: UUID
    public var title: String
    public var command: String
    public var confirm: Bool
    public var showResult: Bool
    public var timeoutSeconds: Int
    public var order: Int
    public var lastResult: String

    public init(
        id: UUID = UUID(),
        machineID: UUID,
        title: String,
        command: String,
        confirm: Bool = true,
        showResult: Bool = false,
        timeoutSeconds: Int = 20,
        order: Int = 0,
        lastResult: String = ""
    ) {
        self.id = id
        self.machineID = machineID
        self.title = title
        self.command = command
        self.confirm = confirm
        self.showResult = showResult
        self.timeoutSeconds = timeoutSeconds
        self.order = order
        self.lastResult = lastResult
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        machineID = try container.decode(UUID.self, forKey: .machineID)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        command = try container.decodeIfPresent(String.self, forKey: .command) ?? ""
        confirm = try container.decodeIfPresent(Bool.self, forKey: .confirm) ?? true
        showResult = try container.decodeIfPresent(Bool.self, forKey: .showResult) ?? false
        timeoutSeconds = try container.decodeIfPresent(Int.self, forKey: .timeoutSeconds) ?? 20
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0
        lastResult = try container.decodeIfPresent(String.self, forKey: .lastResult) ?? ""
    }
}

public enum AppAppearance: String, Codable, Equatable, Sendable, CaseIterable {
    case system
    case light
    case dark

    public var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var appearance: AppAppearance
    /// New buttons start with Ask before running turned on.
    public var confirmNewButtons: Bool
    /// The machine whose buttons appear in the menu bar. Nil uses the first machine.
    public var menuBarMachineID: UUID?

    public init(
        appearance: AppAppearance = .system,
        confirmNewButtons: Bool = true,
        menuBarMachineID: UUID? = nil
    ) {
        self.appearance = appearance
        self.confirmNewButtons = confirmNewButtons
        self.menuBarMachineID = menuBarMachineID
    }

    private enum CodingKeys: String, CodingKey {
        case appearance
        case confirmNewButtons
        case menuBarMachineID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        confirmNewButtons = try container.decodeIfPresent(Bool.self, forKey: .confirmNewButtons) ?? true
        menuBarMachineID = try container.decodeIfPresent(UUID.self, forKey: .menuBarMachineID)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(confirmNewButtons, forKey: .confirmNewButtons)
        try container.encodeIfPresent(menuBarMachineID, forKey: .menuBarMachineID)
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public var machines: [Machine]
    public var buttons: [CommandButton]
    public var sshKeyPath: String
    public var settings: AppSettings

    public init(
        machines: [Machine] = [],
        buttons: [CommandButton] = [],
        sshKeyPath: String = "",
        settings: AppSettings = AppSettings()
    ) {
        self.machines = machines
        self.buttons = buttons
        self.sshKeyPath = sshKeyPath
        self.settings = settings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        machines = try container.decodeIfPresent([Machine].self, forKey: .machines) ?? []
        buttons = try container.decodeIfPresent([CommandButton].self, forKey: .buttons) ?? []
        sshKeyPath = try container.decodeIfPresent(String.self, forKey: .sshKeyPath) ?? ""
        settings = try container.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
    }
}

public enum ButtonRules {
    public static func shouldConfirm(_ button: CommandButton) -> Bool {
        button.confirm
    }

    public static func buttons(for machineID: UUID, in buttons: [CommandButton]) -> [CommandButton] {
        buttons
            .filter { $0.machineID == machineID }
            .sorted { lhs, rhs in
                if lhs.order == rhs.order { return lhs.title < rhs.title }
                return lhs.order < rhs.order
            }
    }

    public struct StarterOffer: Equatable, Sendable, Identifiable {
        public var id: String { title }
        public var title: String
        public var command: String
        public var needsSudoRule: Bool
        public var startsOn: Bool
    }

    public static let starterOffers: [StarterOffer] = [
        StarterOffer(title: "Disk", command: "df -h", needsSudoRule: false, startsOn: true),
        StarterOffer(title: "Uptime", command: "uptime", needsSudoRule: false, startsOn: true),
        StarterOffer(title: "Who is logged in", command: "who", needsSudoRule: false, startsOn: true),
        StarterOffer(title: "Reboot", command: "sudo -n reboot", needsSudoRule: true, startsOn: false),
        StarterOffer(title: "Shut down", command: "sudo -n poweroff", needsSudoRule: true, startsOn: false)
    ]

    public static let suggestions: [(title: String, command: String)] = starterOffers.map {
        ($0.title, $0.command)
    }

    public static func sudoRule(for user: String) -> String {
        let name = Validation.trimmed(user)
        let account = name.isEmpty ? "user" : name
        return "\(account) ALL=(ALL) NOPASSWD: /sbin/reboot, /sbin/poweroff"
    }
}
