import CryptoKit
import Foundation
import GameNetworkService
import Observation
import ServiceManagement

/// The root daemon that tunes the network during a GeForce NOW session, as the app sees it.
@Observable @MainActor
public final class NetworkServiceStatus {
    public enum Installation { case notInstalled, awaitingApproval, installed }

    public private(set) var installation = Installation.notInstalled
    public private(set) var isEnabled = true
    public private(set) var isSessionActive = false
    public private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    public private(set) var daemonLog = ""
    public private(set) var lastError: String?

    /// The daemon ships inside the app; macOS asks once to allow it in System Settings.
    private let daemon: SMAppService
    private let daemonExecutable: String
    private let paths: ServicePaths
    private var reload: Task<Void, Never>?
    private static let registeredDigestKey = "serviceBinaryDigest"

    /// `plistName` and `daemonExecutable` name what the calling app embeds.
    public init(plistName: String, daemonExecutable: String, paths: ServicePaths) {
        daemon = SMAppService.daemon(plistName: plistName)
        self.daemonExecutable = daemonExecutable
        self.paths = paths
        refresh()
        reload = Task { [weak self] in await self?.reloadIfUpdated() }
    }

    public var isInstalled: Bool { installation == .installed }

    public var summary: String {
        switch installation {
        case .notInstalled: String(localized: "Service not installed", bundle: .module)
        case .awaitingApproval: String(localized: "Waiting for approval", bundle: .module)
        case .installed where isSessionActive: isEnabled ? String(localized: "In game", bundle: .module) : String(localized: "Restoring…", bundle: .module)
        case .installed: isEnabled ? String(localized: "Waiting for GeForce NOW", bundle: .module) : String(localized: "Paused", bundle: .module)
        }
    }

    /// Cheap enough for the menu bar to poll. Values are assigned only when they change,
    /// since every assignment redraws the observers, the menu bar image included.
    public func refresh() {
        let files = FileManager.default
        update(\.isEnabled, !files.fileExists(atPath: paths.pauseFlag.path))
        update(\.isSessionActive, files.fileExists(atPath: paths.sessionState.path))
        switch daemon.status {
        case .enabled: update(\.installation, .installed)
        case .requiresApproval: update(\.installation, .awaitingApproval)
        default: update(\.installation, .notInstalled)
        }
    }

    public func install() {
        do {
            try registerDaemon()
        } catch {
            // The first registration fails until the user allows the app in System Settings.
            if daemon.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                lastError = error.localizedDescription
            }
        }
        refresh()
    }

    /// launchd stops the daemon, which restores AWDL and AirDrop first if a session is open.
    public func uninstall() async {
        // A reload still retrying would register the daemon again afterwards.
        reload?.cancel()
        await reload?.value
        do {
            try await daemon.unregister()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    public func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try FileManager.default.removeItem(at: paths.pauseFlag)
            } else {
                try Data().write(to: paths.pauseFlag)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    public func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastError = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Reads only the end of the log, which the daemon appends to forever.
    public func readLog() {
        guard let handle = try? FileHandle(forReadingFrom: paths.log) else { return update(\.daemonLog, "") }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let offset = size > 16_384 ? size - 16_384 : 0
        try? handle.seek(toOffset: offset)
        update(\.daemonLog, lastLines(of: handle.readDataToEndOfFile(), readFromOffset: offset, limit: 80))
    }

    private func update<Value: Equatable>(_ property: ReferenceWritableKeyPath<NetworkServiceStatus, Value>, _ value: Value) {
        if self[keyPath: property] != value { self[keyPath: property] = value }
    }

    private func registerDaemon() throws {
        try daemon.register()
        UserDefaults.standard.set(daemonDigest(), forKey: Self.registeredDigestKey)
        lastError = nil
    }

    /// launchd keeps running the previous daemon binary after the app is updated, so the service is reloaded once.
    private func reloadIfUpdated() async {
        guard daemon.status == .enabled, let digest = daemonDigest(),
              UserDefaults.standard.string(forKey: Self.registeredDigestKey) != digest else { return }
        do {
            try await daemon.unregister()
        } catch {
            lastError = error.localizedDescription
            return refresh()
        }
        // macOS refuses a registration right after an unregistration ("Operation not permitted") for a moment.
        for attempt in 1...10 where !Task.isCancelled {
            do {
                try registerDaemon()
                break
            } catch {
                if attempt == 10 { lastError = error.localizedDescription }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        refresh()
    }

    private func daemonDigest() -> String? {
        guard let url = Bundle.main.url(forAuxiliaryExecutable: daemonExecutable),
              let binary = try? Data(contentsOf: url) else { return nil }
        return SHA256.hash(data: binary).map { String(format: "%02x", $0) }.joined()
    }
}
