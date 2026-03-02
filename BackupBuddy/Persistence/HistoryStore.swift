import Foundation
import os

@Observable @MainActor
final class HistoryStore {
    private(set) var records: [BackupRecord] = []

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "HistoryStore")

    @ObservationIgnored
    private let fileURL: URL

    init() {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            let fallback = FileManager.default.temporaryDirectory.appendingPathComponent("BackupBuddy", isDirectory: true)
            self.fileURL = fallback.appendingPathComponent("history.json")
            createDirectoryIfNeeded(fallback)
            load()
            return
        }
        let directory = appSupport.appendingPathComponent("BackupBuddy", isDirectory: true)
        self.fileURL = directory.appendingPathComponent("history.json")

        createDirectoryIfNeeded(directory)
        load()
    }

    func append(_ record: BackupRecord) {
        records.insert(record, at: 0)
        trimIfNeeded()
        save()
        logger.info("Record ajoute pour profil \(record.profileId) (\(record.status.rawValue))")
    }

    func records(for profileId: UUID) -> [BackupRecord] {
        records.filter { $0.profileId == profileId }
    }

    func lastRecord(for profileId: UUID) -> BackupRecord? {
        records.first { $0.profileId == profileId }
    }

    func clearRecords(for profileId: UUID) {
        records.removeAll { $0.profileId == profileId }
        save()
        logger.info("Historique efface pour profil \(profileId)")
    }

    // MARK: - Private

    private func createDirectoryIfNeeded(_ directory: URL) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            do {
                try fm.createDirectory(at: directory, withIntermediateDirectories: true)
                logger.info("Dossier Application Support cree")
            } catch {
                logger.error("Erreur creation dossier : \(error.localizedDescription)")
            }
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            logger.info("Pas de fichier historique existant")
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            records = try decoder.decode([BackupRecord].self, from: data)
            logger.info("Charge \(self.records.count) record(s)")
        } catch {
            logger.error("Erreur chargement historique : \(error.localizedDescription)")
        }
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(records)
            try data.write(to: fileURL, options: .atomic)
            logger.debug("Historique sauvegarde (\(self.records.count) records)")
        } catch {
            logger.error("Erreur sauvegarde historique : \(error.localizedDescription)")
        }
    }

    private enum Constants {
        static let maxRecords = 500
    }

    private func trimIfNeeded() {
        if records.count > Constants.maxRecords {
            records = Array(records.prefix(Constants.maxRecords))
            logger.info("Historique tronque a \(Constants.maxRecords) records")
        }
    }
}
