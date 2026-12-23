import Foundation

/// Files shared by an app and its root daemon. The log path is repeated in the launchd plist.
public struct ServicePaths: Sendable {
    /// Exists while a session is open; holds what the daemon must restore.
    public let sessionState: URL
    /// Created by the app to pause the service. Anyone can write it, but it can only disable.
    public let pauseFlag: URL
    public let log: URL

    /// Each app that carries the daemon has its own name, so two installed side by side never share a state.
    public init(name: String) {
        sessionState = URL(filePath: "/var/db/\(name).state")
        pauseFlag = URL(filePath: "/Users/Shared/\(name).disabled")
        log = URL(filePath: "/var/log/\(name).log")
    }

    public static let cue = ServicePaths(name: "cue-network-service")
}
