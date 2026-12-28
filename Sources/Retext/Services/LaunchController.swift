import Foundation

final class LaunchController {
    /// The bundle identifier used before the app was renamed to Retext; needed only to migrate data.
    static let formerIdentifier = "com.inplaceai.desktop"

    private let jobLabel = "com.artlands.retext.launch"
    private let plistURL: URL
    private let formerPlistURL: URL
    private let applicationURL: URL

    init(directory: URL? = nil, applicationURL: URL = Bundle.main.bundleURL) {
        let directory = directory ?? FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)
            .first!.appendingPathComponent("LaunchAgents", isDirectory: true)
        self.plistURL = directory.appendingPathComponent(jobLabel + ".plist")
        self.formerPlistURL = directory.appendingPathComponent(Self.formerIdentifier + ".launch.plist")
        self.applicationURL = applicationURL
    }

    func isStartAtLogin() -> Bool {
        [plistURL, formerPlistURL].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    func setStartAtLogin(_ enabled: Bool) throws {
        if enabled {
            guard applicationURL.pathExtension == "app" else {
                throw LaunchError.appBundleRequired
            }
            try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "Label": jobLabel,
                "ProgramArguments": ["/usr/bin/open", "-g", "-a", applicationURL.path, "--args", "--background"],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
        } else if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
        if FileManager.default.fileExists(atPath: formerPlistURL.path) {
            try FileManager.default.removeItem(at: formerPlistURL)
        }
    }
}

private enum LaunchError: LocalizedError {
    case appBundleRequired
    var errorDescription: String? {
        "Launch the installed Retext app before enabling Start at login."
    }
}
