import Foundation

struct BackupRecord: Codable, Identifiable {
    var id: UUID
    var profileId: UUID
    var timestamp: Date
    var folderName: String
    var sizeBytes: Int64
    var durationSeconds: TimeInterval
    var status: Status
    var sourcesCount: Int

    var failedFiles: [FailedFile]

    enum Status: String, Codable {
        case success
        case partial
        case failed
    }

    struct FailedFile: Codable, Identifiable {
        var id: String { path }
        var path: String
        var reason: String
        var isSystemFile: Bool

        static func classify(path: String, reason: String) -> FailedFile {
            let systemPatterns = [".DS_Store", ".Spotlight-V100", ".Trashes", ".fseventsd", "._", ".TemporaryItems"]
            let isSystem = systemPatterns.contains { path.contains($0) }
            return FailedFile(path: path, reason: reason, isSystemFile: isSystem)
        }
    }

    init(
        id: UUID = UUID(),
        profileId: UUID,
        timestamp: Date = Date(),
        folderName: String,
        sizeBytes: Int64 = 0,
        durationSeconds: TimeInterval = 0,
        status: Status,
        sourcesCount: Int,
        failedFiles: [FailedFile] = []
    ) {
        self.id = id
        self.profileId = profileId
        self.timestamp = timestamp
        self.folderName = folderName
        self.sizeBytes = sizeBytes
        self.durationSeconds = durationSeconds
        self.status = status
        self.sourcesCount = sourcesCount
        self.failedFiles = failedFiles
    }
}
