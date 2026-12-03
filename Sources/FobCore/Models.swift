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
        icon: String = FobIcon.pc.rawValue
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
        icon = FobIcon.symbol(for: try container.decodeIfPresent(String.self, forKey: .icon) ?? "", fallback: .pc)
    }
}

public enum FobIcon: String, CaseIterable, Identifiable, Sendable {
    public enum Group: String, CaseIterable, Sendable {
        case devices = "Devices"
        case general = "General"
        case power = "Power"
        case files = "Files"
        case network = "Network"
        case time = "Time and people"
    }

    case pc = "desktopcomputer"
    case laptop = "laptopcomputer"
    case macMini = "macmini"
    case studio = "macstudio"
    case server = "server.rack"
    case display = "display"
    case phone = "iphone"
    case tablet = "ipad"
    case mac = "apple.logo"
    case linux = "fob.linux"
    case windows = "fob.windows"
    case nas = "internaldrive"
    case printer = "printer"
    case keyboard = "keyboard"
    case terminal = "terminal"
    case command = "command"
    case code = "chevron.left.forwardslash.chevron.right"
    case gear = "gearshape"
    case tools = "wrench.and.screwdriver"
    case hammer = "hammer"
    case search = "magnifyingglass"
    case info = "info.circle"
    case done = "checkmark.circle"
    case bell = "bell"
    case flag = "flag"
    case star = "star"
    case heart = "heart"
    case tag = "tag"
    case look = "eye"
    case debug = "ladybug"
    case light = "lightbulb"
    case alert = "exclamationmark.triangle"
    case power = "power"
    case restart = "arrow.clockwise"
    case bolt = "bolt"
    case play = "play"
    case pause = "pause"
    case stop = "stop"
    case moon = "moon"
    case sun = "sun.max"
    case lock = "lock"
    case unlock = "lock.open"
    case key = "key"
    case shield = "shield"
    case drive = "externaldrive"
    case folder = "folder"
    case document = "doc.text"
    case archive = "archivebox"
    case download = "tray.and.arrow.down"
    case share = "square.and.arrow.up"
    case trash = "trash"
    case copy = "doc.on.doc"
    case package = "shippingbox"
    case usage = "chart.bar"
    case memory = "memorychip"
    case processor = "cpu"
    case network = "network"
    case wifi = "wifi"
    case web = "globe"
    case link = "link"
    case radio = "antenna.radiowaves.left.and.right"
    case mail = "envelope"
    case send = "paperplane"
    case cloud = "cloud"
    case sync = "arrow.triangle.2.circlepath"
    case person = "person"
    case people = "person.2"
    case clock = "clock"
    case calendar = "calendar"
    case home = "house"
    case building = "building.2"
    case camera = "camera"
    case sound = "speaker.wave.2"
    case battery = "battery.100"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .pc: return "PC"
        case .laptop: return "Laptop"
        case .macMini: return "Mac mini"
        case .studio: return "Studio"
        case .server: return "Server"
        case .display: return "Display"
        case .phone: return "iPhone"
        case .tablet: return "iPad"
        case .mac: return "macOS"
        case .linux: return "Linux"
        case .windows: return "Windows"
        case .nas: return "NAS"
        case .printer: return "Printer"
        case .keyboard: return "Keyboard"
        case .terminal: return "Terminal"
        case .command: return "Command"
        case .code: return "Code"
        case .gear: return "Settings"
        case .tools: return "Tools"
        case .hammer: return "Build"
        case .search: return "Search"
        case .info: return "Info"
        case .done: return "Done"
        case .bell: return "Bell"
        case .flag: return "Flag"
        case .star: return "Star"
        case .heart: return "Heart"
        case .tag: return "Tag"
        case .look: return "Who"
        case .debug: return "Debug"
        case .light: return "Light"
        case .alert: return "Alert"
        case .power: return "Power"
        case .restart: return "Restart"
        case .bolt: return "Bolt"
        case .play: return "Play"
        case .pause: return "Pause"
        case .stop: return "Stop"
        case .moon: return "Sleep"
        case .sun: return "Day"
        case .lock: return "Lock"
        case .unlock: return "Unlock"
        case .key: return "Key"
        case .shield: return "Shield"
        case .drive: return "Drive"
        case .folder: return "Folder"
        case .document: return "Document"
        case .archive: return "Archive"
        case .download: return "Download"
        case .share: return "Share"
        case .trash: return "Trash"
        case .copy: return "Copy"
        case .package: return "Package"
        case .usage: return "Usage"
        case .memory: return "Memory"
        case .processor: return "Processor"
        case .network: return "Network"
        case .wifi: return "Wi-Fi"
        case .web: return "Web"
        case .link: return "Link"
        case .radio: return "Radio"
        case .mail: return "Mail"
        case .send: return "Send"
        case .cloud: return "Cloud"
        case .sync: return "Sync"
        case .person: return "Person"
        case .people: return "People"
        case .clock: return "Clock"
        case .calendar: return "Calendar"
        case .home: return "Home"
        case .building: return "Building"
        case .camera: return "Camera"
        case .sound: return "Sound"
        case .battery: return "Battery"
        }
    }

    public var group: Group {
        switch self {
        case .pc, .laptop, .macMini, .studio, .server, .display, .phone, .tablet, .mac, .linux, .windows, .nas, .printer, .keyboard:
            return .devices
        case .terminal, .command, .code, .gear, .tools, .hammer, .search, .info, .done, .bell, .flag, .star, .heart, .tag, .look, .debug, .light, .alert:
            return .general
        case .power, .restart, .bolt, .play, .pause, .stop, .moon, .sun, .lock, .unlock, .key, .shield:
            return .power
        case .drive, .folder, .document, .archive, .download, .share, .trash, .copy, .package, .usage, .memory, .processor:
            return .files
        case .network, .wifi, .web, .link, .radio, .mail, .send, .cloud, .sync:
            return .network
        case .person, .people, .clock, .calendar, .home, .building, .camera, .sound, .battery:
            return .time
        }
    }

    /// A menu-bar item can only draw a system symbol. Linux and Windows keep their drawn marks everywhere else.
    public var menuSymbol: String {
        switch self {
        case .linux, .windows: return FobIcon.pc.rawValue
        default: return rawValue
        }
    }

    public static func resolve(_ stored: String, fallback: FobIcon) -> FobIcon {
        allCases.first { $0.rawValue == stored } ?? fallback
    }

    public static func symbol(for stored: String, fallback: FobIcon) -> String {
        resolve(stored, fallback: fallback).rawValue
    }

    public static func title(for stored: String, fallback: FobIcon) -> String {
        resolve(stored, fallback: fallback).title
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
    public var icon: String

    public init(
        id: UUID = UUID(),
        machineID: UUID,
        title: String,
        command: String,
        confirm: Bool = true,
        showResult: Bool = false,
        timeoutSeconds: Int = 20,
        order: Int = 0,
        lastResult: String = "",
        icon: String = FobIcon.terminal.rawValue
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
        self.icon = icon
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
        icon = FobIcon.symbol(for: try container.decodeIfPresent(String.self, forKey: .icon) ?? "", fallback: .terminal)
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
