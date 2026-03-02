import Foundation

struct BackupProfile: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var sources: [String]
    var destinationVolumeName: String
    var destinationVolumeUUID: String
    var destinationVolumeFormat: String
    var destinationSubpath: String
    var maxVersions: Int
    var exclusions: [String]
    var autoBackupOnMount: Bool
    var hasCompletedInitialBackup: Bool
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        name: String,
        sources: [String] = [],
        destinationVolumeName: String = "",
        destinationVolumeUUID: String = "",
        destinationVolumeFormat: String = "",
        destinationSubpath: String = "BackupBuddy",
        maxVersions: Int = 5,
        exclusions: [String] = Constants.defaultExclusions,
        autoBackupOnMount: Bool = true,
        hasCompletedInitialBackup: Bool = false,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.sources = sources
        self.destinationVolumeName = destinationVolumeName
        self.destinationVolumeUUID = destinationVolumeUUID
        self.destinationVolumeFormat = destinationVolumeFormat
        self.destinationSubpath = destinationSubpath
        self.maxVersions = maxVersions
        self.exclusions = exclusions
        self.autoBackupOnMount = autoBackupOnMount
        self.hasCompletedInitialBackup = hasCompletedInitialBackup
        self.isEnabled = isEnabled
    }

    // MARK: - Backward Compatibility

    private enum CodingKeys: String, CodingKey {
        case id, name, sources
        case destinationVolumeName, destinationVolumeUUID, destinationVolumeFormat
        case destinationSubpath, maxVersions, exclusions
        case autoBackupOnMount, hasCompletedInitialBackup, isEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        sources = try container.decode([String].self, forKey: .sources)
        destinationVolumeName = try container.decode(String.self, forKey: .destinationVolumeName)
        destinationVolumeUUID = try container.decode(String.self, forKey: .destinationVolumeUUID)
        destinationVolumeFormat = try container.decodeIfPresent(String.self, forKey: .destinationVolumeFormat) ?? ""
        destinationSubpath = try container.decode(String.self, forKey: .destinationSubpath)
        maxVersions = try container.decode(Int.self, forKey: .maxVersions)
        exclusions = try container.decode([String].self, forKey: .exclusions)
        autoBackupOnMount = try container.decode(Bool.self, forKey: .autoBackupOnMount)
        hasCompletedInitialBackup = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedInitialBackup) ?? false
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
    }
}

private enum Constants {
    static let defaultExclusions: [String] = [
        ".DS_Store",
        ".Spotlight-V100",
        ".Trashes",
        ".fseventsd",
        "._*",
        ".TemporaryItems",
    ]
}
