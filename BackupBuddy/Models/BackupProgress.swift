import Foundation

struct BackupProgress {
    var profileId: UUID
    var totalSources: Int
    var currentSourceIndex: Int
    var currentFile: String
    var fileProgress: Double
    var filesTransferred: Int
    var totalFiles: Int

    var overallProgress: Double {
        guard totalSources > 0 else { return 0 }
        let sourceWeight = 1.0 / Double(totalSources)
        let completedSourcesProgress = Double(currentSourceIndex) * sourceWeight
        let currentSourceProgress = fileProgress * sourceWeight
        return completedSourcesProgress + currentSourceProgress
    }

    var sourcesDescription: String {
        "\(currentSourceIndex + 1)/\(totalSources)"
    }

    static let zero = BackupProgress(
        profileId: UUID(),
        totalSources: 0,
        currentSourceIndex: 0,
        currentFile: "",
        fileProgress: 0,
        filesTransferred: 0,
        totalFiles: 0
    )
}
