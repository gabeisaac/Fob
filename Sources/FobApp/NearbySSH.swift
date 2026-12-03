import Foundation

struct NearbyMachine: Identifiable, Equatable {
    var id: String { host }
    var name: String
    var host: String
}

/// Browses `_ssh._tcp.` on the local network and keeps the host names it finds.
@MainActor
final class NearbySSH: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    @Published private(set) var machines: [NearbyMachine] = []

    private var browser: NetServiceBrowser?
    private var resolving: [NetService] = []

    func start() {
        stop()
        machines = []
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        browser.searchForServices(ofType: "_ssh._tcp.", inDomain: "local.")
    }

    func stop() {
        browser?.stop()
        browser = nil
        resolving.forEach { $0.stop() }
        resolving.removeAll()
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        MainActor.assumeIsolated {
            service.delegate = self
            resolving.append(service)
            service.resolve(withTimeout: 5)
        }
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        MainActor.assumeIsolated {
            resolving.removeAll { $0 == service }
        }
    }

    nonisolated func netServiceDidResolveAddress(_ sender: NetService) {
        MainActor.assumeIsolated {
            let raw = sender.hostName ?? ""
            let host = raw.hasSuffix(".") ? String(raw.dropLast()) : raw
            let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if !machines.contains(where: { $0.host.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                machines.append(NearbyMachine(name: sender.name, host: trimmed))
            }
            resolving.removeAll { $0 == sender }
        }
    }

    nonisolated func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        MainActor.assumeIsolated {
            resolving.removeAll { $0 == sender }
        }
    }
}
