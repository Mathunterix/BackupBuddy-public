import Foundation
import os

@Observable @MainActor
final class BackupEngine {

    private(set) var states: [UUID: BackupState] = [:]

    @ObservationIgnored
    private var currentRsync: RsyncProcess?

    @ObservationIgnored
    private var cancelledBackupId: UUID?

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "BackupEngine")

    private enum Constants {
        static let timestampFormat = "yyyy-MM-dd_HHmmss"
        static let manifestFilename = "manifest.json"
        static let minFreeSpaceBytes: Int64 = 100 * 1024 * 1024 // 100 MB
    }

    // MARK: - Public

    func runBackup(profile: BackupProfile, mountPoint: URL) async throws -> BackupRecord {
        let startTime = Date()
        cancelledBackupId = nil
        states[profile.id] = .preparing

        let profileFolder = Self.sanitizedProfileName(profile.name)
        let destinationBase = mountPoint
            .appendingPathComponent(profile.destinationSubpath)
            .appendingPathComponent(profileFolder)

        // Vérifier les sources
        for source in profile.sources {
            guard FileManager.default.fileExists(atPath: source) else {
                let error = BackupError.sourceNotFound(path: source)
                states[profile.id] = .failed(error)
                throw error
            }
        }

        // Vérifier l'espace libre
        try checkFreeSpace(at: mountPoint)

        // Créer le dossier timestamp
        let timestamp = formatTimestamp(startTime)
        let versionURL = destinationBase.appendingPathComponent(timestamp)
        try FileManager.default.createDirectory(at: versionURL, withIntermediateDirectories: true)

        logger.info("Backup demarre: \(profile.name) → \(versionURL.path, privacy: .public)")

        // Prévenir App Nap
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "BackupBuddy: backup \(profile.name)"
        )

        defer {
            ProcessInfo.processInfo.endActivity(activity)
        }

        // Format disque
        let supportsHardLinks = volumeSupportsHardLinks(at: mountPoint)
        let previousVersion = findPreviousVersion(in: destinationBase, excluding: timestamp)

        var sourceResults: [(source: String, result: RsyncResult)] = []

        do {
            for (index, source) in profile.sources.enumerated() {
                guard cancelledBackupId != profile.id, !Task.isCancelled else {
                    throw BackupError.cancelled
                }

                let sourceName = URL(fileURLWithPath: source).lastPathComponent
                let sourceDestination = versionURL.appendingPathComponent(sourceName)
                try FileManager.default.createDirectory(at: sourceDestination, withIntermediateDirectories: true)

                // Progression initiale
                states[profile.id] = .syncing(BackupProgress(
                    profileId: profile.id,
                    totalSources: profile.sources.count,
                    currentSourceIndex: index,
                    currentFile: "",
                    fileProgress: 0,
                    filesTransferred: 0,
                    totalFiles: 0
                ))

                // --link-dest si APFS avec version précédente
                var additionalArgs: [String] = []
                if supportsHardLinks, let prev = previousVersion {
                    let prevSourceDir = prev.appendingPathComponent(sourceName)
                    if FileManager.default.fileExists(atPath: prevSourceDir.path) {
                        additionalArgs = ["--link-dest", prevSourceDir.path]
                    }
                }

                let rsync = RsyncProcess()
                currentRsync = rsync

                let profileId = profile.id
                let totalSources = profile.sources.count
                await rsync.configure(onProgress: { [weak self] rsyncProgress in
                    guard let self else { return }
                    self.states[profileId] = .syncing(BackupProgress(
                        profileId: profileId,
                        totalSources: totalSources,
                        currentSourceIndex: index,
                        currentFile: rsyncProgress.currentFile,
                        fileProgress: Double(rsyncProgress.filePercentage) / 100.0,
                        filesTransferred: rsyncProgress.filesTransferred,
                        totalFiles: 0
                    ))
                })

                let result = try await rsync.run(
                    sources: [source],
                    destination: sourceDestination.path,
                    exclusions: profile.exclusions,
                    additionalArgs: additionalArgs
                )

                currentRsync = nil
                sourceResults.append((source, result))
            }
        } catch {
            currentRsync = nil
            cleanupPartialBackup(at: versionURL)

            let backupError: BackupError
            if let existing = error as? BackupError {
                backupError = existing
            } else {
                backupError = BackupError.rsyncFailed(exitCode: -1, stderr: error.localizedDescription)
            }
            states[profile.id] = .failed(backupError)
            throw backupError
        }

        // Calculer la taille
        let sizeBytes = directorySize(at: versionURL)

        // Écrire manifest.json
        let manifest = buildManifest(
            latestVersion: timestamp,
            destinationBase: destinationBase,
            newVersionSize: sizeBytes
        )
        writeManifest(manifest, to: destinationBase)

        // Rotation des anciennes versions
        rotateVersions(in: destinationBase, maxVersions: profile.maxVersions)

        // Créer le BackupRecord
        let duration = Date().timeIntervalSince(startTime)
        let hasFailure = sourceResults.contains { !$0.result.isSuccess && !$0.result.isPartial }
        let hasPartial = sourceResults.contains { $0.result.isPartial }

        let status: BackupRecord.Status
        if hasFailure {
            status = .failed
        } else if hasPartial {
            status = .partial
        } else {
            status = .success
        }

        let record = BackupRecord(
            profileId: profile.id,
            timestamp: startTime,
            folderName: timestamp,
            sizeBytes: sizeBytes,
            durationSeconds: duration,
            status: status,
            sourcesCount: profile.sources.count
        )

        states[profile.id] = .completed(record)

        logger.info("Backup termine: \(profile.name) \(status.rawValue), \(String(format: "%.1fs", duration))")

        return record
    }

    func cancelBackup(profileId: UUID) {
        cancelledBackupId = profileId
        if let rsync = currentRsync {
            Task { await rsync.cancel() }
        }
        logger.info("Annulation demandee pour profil \(profileId)")
    }

    func state(for profileId: UUID) -> BackupState {
        states[profileId] ?? .idle
    }

    // MARK: - Private: Nom de profil

    private static func sanitizedProfileName(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Default" : cleaned
    }

    // MARK: - Private: Espace libre

    private func checkFreeSpace(at url: URL) throws {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys) else {
            logger.warning("Impossible de lire l'espace libre sur \(url.path, privacy: .public)")
            return
        }
        // volumeAvailableCapacityForImportantUsage retourne 0 sur exFAT → fallback sur volumeAvailableCapacity
        let importantUsage = values.volumeAvailableCapacityForImportantUsage ?? 0
        let available = importantUsage > 0 ? importantUsage : Int64(values.volumeAvailableCapacity ?? 0)
        guard available > 0 else {
            logger.warning("Impossible de determiner l'espace libre sur \(url.path, privacy: .public)")
            return
        }
        guard available >= Constants.minFreeSpaceBytes else {
            throw BackupError.diskFull(available: available, required: Constants.minFreeSpaceBytes)
        }
    }

    // MARK: - Private: Timestamp

    private func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = Constants.timestampFormat
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date)
    }

    // MARK: - Private: Format disque

    private func volumeSupportsHardLinks(at url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.volumeSupportsHardLinksKey])
        return values?.volumeSupportsHardLinks ?? false
    }

    private func findPreviousVersion(in destinationBase: URL, excluding current: String) -> URL? {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: destinationBase,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        return contents
            .filter { url in
                let name = url.lastPathComponent
                return name != current
                    && name != Constants.manifestFilename
                    && ((try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true)
            }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .first
    }

    // MARK: - Private: Taille dossier

    private func directorySize(at url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey]) {
                total += Int64(values.totalFileAllocatedSize ?? 0)
            }
        }
        return total
    }

    // MARK: - Private: Manifest

    private func buildManifest(latestVersion: String, destinationBase: URL, newVersionSize: Int64) -> BackupManifest {
        let manifestURL = destinationBase.appendingPathComponent(Constants.manifestFilename)
        var existingVersions: [BackupManifest.VersionInfo] = []

        if let data = try? Data(contentsOf: manifestURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let existing = try? decoder.decode(BackupManifest.self, from: data) {
                existingVersions = existing.versions
            }
        }

        existingVersions.append(BackupManifest.VersionInfo(
            folderName: latestVersion,
            timestamp: Date(),
            sizeBytes: newVersionSize
        ))

        return BackupManifest(
            latestVersion: latestVersion,
            versions: existingVersions,
            lastUpdated: Date()
        )
    }

    private func writeManifest(_ manifest: BackupManifest, to destinationBase: URL) {
        let manifestURL = destinationBase.appendingPathComponent(Constants.manifestFilename)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        do {
            let data = try encoder.encode(manifest)
            try data.write(to: manifestURL, options: [.atomic])
            logger.info("Manifest ecrit: \(manifest.latestVersion, privacy: .public)")
        } catch {
            logger.error("Erreur ecriture manifest: \(error.localizedDescription)")
        }
    }

    // MARK: - Private: Rotation

    private func rotateVersions(in destinationBase: URL, maxVersions: Int) {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: destinationBase,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let versions = contents
            .filter { url in
                url.lastPathComponent != Constants.manifestFilename
                    && ((try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true)
            }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        guard versions.count > maxVersions else { return }

        let toRemove = versions.prefix(versions.count - maxVersions)
        let removedNames = Set(toRemove.map { $0.lastPathComponent })

        for versionURL in toRemove {
            do {
                try FileManager.default.removeItem(at: versionURL)
                logger.info("Rotation: supprime \(versionURL.lastPathComponent, privacy: .public)")
            } catch {
                logger.error("Erreur rotation \(versionURL.lastPathComponent): \(error.localizedDescription)")
            }
        }

        // Mettre à jour manifest après rotation
        let manifestURL = destinationBase.appendingPathComponent(Constants.manifestFilename)
        if let data = try? Data(contentsOf: manifestURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if var manifest = try? decoder.decode(BackupManifest.self, from: data) {
                manifest.versions.removeAll { removedNames.contains($0.folderName) }
                writeManifest(manifest, to: destinationBase)
            }
        }
    }

    // MARK: - Private: Cleanup

    private func cleanupPartialBackup(at url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
            logger.info("Cleanup: dossier partiel supprime \(url.lastPathComponent, privacy: .public)")
        } catch {
            logger.error("Erreur cleanup: \(error.localizedDescription)")
        }
    }
}
