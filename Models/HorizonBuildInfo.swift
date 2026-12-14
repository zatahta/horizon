import Foundation

struct HorizonBuildInfo: Equatable, Sendable {
    let displayName: String
    let version: String
    let build: String
    let bundleIdentifier: String

    init(infoDictionary: [String: Any]) {
        let displayName = (infoDictionary["CFBundleDisplayName"] as? String)
            ?? (infoDictionary["CFBundleName"] as? String)
            ?? "Horizon"
        let version = (infoDictionary["CFBundleShortVersionString"] as? String) ?? "0.0.0"
        let build = (infoDictionary["CFBundleVersion"] as? String) ?? "0"
        let bundleIdentifier = (infoDictionary["CFBundleIdentifier"] as? String) ?? "unknown"

        self.displayName = displayName
        self.version = version
        self.build = build
        self.bundleIdentifier = bundleIdentifier
    }

    static var current: HorizonBuildInfo {
        HorizonBuildInfo(infoDictionary: Bundle.main.infoDictionary ?? [:])
    }

    var versionSummary: String {
        "\(version) (\(build))"
    }
}
