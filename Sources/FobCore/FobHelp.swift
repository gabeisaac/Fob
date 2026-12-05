import Foundation

/// The words behind the question-mark help on Mac and iPhone.
public enum FobHelp {
    public static let appearance = "System matches the appearance chosen in System Settings."
    public static let newButtonsAsk = "Starts each new button with Ask before running turned on. You can change it on that button."
    public static let menuBarMachine = "The menu bar shows this machine's buttons. Closing the window leaves Fob running there."
    public static let checkForUpdates = "Fob also checks when it opens, and once a day if it stays open. A newer release puts Update in the toolbar. Nothing installs until you press it."
    public static let askBeforeRunning = "Asks before this button runs. Cancel sends nothing."
    public static let showResult = "Opens the output in a window you can scroll and copy. Off shows nothing about the result."
    public static let commandTimeout = "If the command is still running, Fob stops it and closes the connection."
    public static let host = "The computer Fob connects to. A name or an IP address both work."
    public static let sshUser = "The account on that computer. Commands run as this user."
    public static let sshPort = "Use 22 unless the computer listens on another port."
    public static let connectTimeout = "How long to wait for the computer to answer."
    public static let sudoRule = "Reboot and Shut down need this rule on the computer. The password is not sent."
    public static let testConnection = "Checks that Fob can log in. It does not run one of your buttons."
    public static let trustHostKey = "Saves this machine's identity so later commands can connect."
    public static let replaceHostKey = "Forgets the saved identity and saves the current one. Use this only if you changed the machine on purpose."
    public static let pairAgain = "Uses a password once to install a login key. The password is not saved."
    public static let nearby = "Computers Fob found on this network. Choosing one fills in the host."

    public static func exportList(on device: String) -> String {
        "Saves the machines and buttons. The login key stays on this \(device)."
    }

    public static func importList(on device: String) -> String {
        "Adds to the list or replaces it. A file that contains a private key is refused. The login key stays on this \(device)."
    }

    public static func removeLoginKey(on device: String) -> String {
        "Fob logs in with the existing key and removes only that key. The key on this \(device) stays. The password is not sent."
    }

    public static func starter(_ offer: ButtonRules.StarterOffer) -> String {
        if offer.needsSudoRule {
            return "Runs \(offer.command). Needs a passwordless sudo rule. The password is not sent."
        }
        return "Runs \(offer.command)."
    }
}
