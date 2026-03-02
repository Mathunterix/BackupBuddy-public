import Foundation
import os

@Observable @MainActor
final class BackupScheduler {

    private(set) var isScheduling = false

    @ObservationIgnored
    private var debounceTask: Task<Void, Never>?

    @ObservationIgnored
    private var lastBackupDates: [UUID: Date] = [:]

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "BackupScheduler")

    private enum Constants {
        static let debounceDelay: TimeInterval = 5.0
        static let cooldownInterval: TimeInterval = 300.0 // 5 minutes
    }

    // MARK: - Public

    func scheduleBackups(
        profiles: [BackupProfile],
        mountPoint: URL,
        engine: BackupEngine,
        onComplete: @escaping @MainActor @Sendable (BackupRecord) -> Void
    ) {
        // Annuler le debounce precedent (nouveau mount = restart timer)
        debounceTask?.cancel()

        logger.debug("scheduleBackups: \(profiles.count) profil(s)")

        debounceTask = Task { [weak self] in
            guard let self else { return }

            // Debounce : attendre la stabilisation du disque
            do {
                try await Task.sleep(for: .seconds(Constants.debounceDelay))
            } catch {
                logger.debug("Debounce annule")
                return
            }

            guard !Task.isCancelled else { return }

            // Filtrer les profils eligibles (cooldown respecte)
            let eligible = profiles.filter { self.isEligible($0.id) }

            guard !eligible.isEmpty else {
                logger.info("Aucun profil eligible (cooldown)")
                return
            }

            logger.info("Lancement backups pour \(eligible.count) profil(s)")
            isScheduling = true

            // Lancement sequentiel : un profil a la fois
            for profile in eligible {
                guard !Task.isCancelled else { break }

                do {
                    let record = try await engine.runBackup(profile: profile, mountPoint: mountPoint)
                    lastBackupDates[profile.id] = Date()
                    onComplete(record)
                } catch is CancellationError {
                    logger.info("Backup annule pour \(profile.name), pas de cooldown")
                } catch let error as BackupError where error.isCancelled {
                    logger.info("Backup annule pour \(profile.name), pas de cooldown")
                } catch {
                    logger.error("Backup echoue pour \(profile.name): \(error.localizedDescription)")
                    // Cooldown en cas d'erreur reelle (eviter retry en boucle)
                    lastBackupDates[profile.id] = Date()
                }
            }

            isScheduling = false
        }
    }

    func cancelAll() {
        debounceTask?.cancel()
        debounceTask = nil
        isScheduling = false
        logger.info("Tous les backups annules")
    }

    func isEligible(_ profileId: UUID) -> Bool {
        guard let lastDate = lastBackupDates[profileId] else { return true }
        return Date().timeIntervalSince(lastDate) >= Constants.cooldownInterval
    }

    func lastBackupDate(for profileId: UUID) -> Date? {
        lastBackupDates[profileId]
    }
}
