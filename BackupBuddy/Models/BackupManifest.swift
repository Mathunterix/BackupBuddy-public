import Foundation

struct BackupManifest: Codable {
    var latestVersion: String
    var versions: [VersionInfo]
    var lastUpdated: Date

    struct VersionInfo: Codable {
        var folderName: String
        var timestamp: Date
        var sizeBytes: Int64
    }

    static let empty = BackupManifest(
        latestVersion: "",
        versions: [],
        lastUpdated: Date()
    )
}
