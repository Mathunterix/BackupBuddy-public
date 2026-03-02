import Foundation
import Observation
import os

@Observable @MainActor
final class AppViewModel {

    let profileStore: ProfileStore
    let historyStore: HistoryStore
    let diskMonitor: DiskMonitor
    let backupEngine: BackupEngine
    let scheduler: BackupScheduler
    let notificationService: NotificationService

    @ObservationIgnored
    private var knownMountedUUIDs: Set<String> = []

    @ObservationIgnored
    private var manualBackupTask: Task<Void, Never>?

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "AppViewModel")

    // MARK: - Computed Properties UI

    var menuBarIcon: String {
        if isBackingUp || scheduler.isScheduling {
            return "externaldrive.badge.timemachine"
        }

        let hasRecentError = profileStore.profiles.contains { profile in
            historyStore.lastRecord(for: profile.id)?.status == .failed
        }
        if hasRecentError { return "externaldrive.badge.exclamationmark" }

        let hasMatchingDisk = profileStore.profiles.contains { profile in
            diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID)
        }
        if !hasMatchingDisk && !profileStore.profiles.isEmpty {
            return "externaldrive"
        }

        return "externaldrive.badge.checkmark"
    }

    var isBackingUp: Bool {
        backupEngine.states.values.contains { state in
            switch state {
            case .preparing, .syncing: return true
            default: return false
            }
        }
    }

    // MARK: - Init

    init() {
        profileStore = ProfileStore()
        historyStore = HistoryStore()
        diskMonitor = DiskMonitor()
        backupEngine = BackupEngine()
        scheduler = BackupScheduler()
        notificationService = NotificationService()

        Task { await notificationService.setup() }
        startMonitoring()
    }

    // MARK: - Actions

    func startManualBackup(profile: BackupProfile) {
        guard !isBackingUp else {
            logger.warning("Backup deja en cours")
            return
        }
        guard let mountPath = diskMonitor.mountPoint(for: profile.destinationVolumeUUID) else {
            logger.warning("Disque non monte pour \(profile.name)")
            return
        }

        manualBackupTask = Task { [weak self] in
            guard let self else { return }
            do {
                let record = try await backupEngine.runBackup(
                    profile: profile,
                    mountPoint: URL(fileURLWithPath: mountPath)
                )
                historyStore.append(record)
                if !profile.hasCompletedInitialBackup && record.status != .failed {
                    var updated = profile
                    updated.hasCompletedInitialBackup = true
                    profileStore.update(updated)
                }
                sendNotification(for: record, profileName: profile.name)
            } catch {
                logger.error("Backup manuel echoue: \(error.localizedDescription)")
                notificationService.notifyFailure(profileName: profile.name, error: error.localizedDescription)
            }
        }
    }

    func backupAll() {
        guard !isBackingUp else { return }

        manualBackupTask = Task { [weak self] in
            guard let self else { return }
            for profile in profileStore.profiles where profile.isEnabled {
                guard let mountPath = diskMonitor.mountPoint(for: profile.destinationVolumeUUID) else { continue }
                guard !Task.isCancelled else { break }
                do {
                    let record = try await backupEngine.runBackup(
                        profile: profile,
                        mountPoint: URL(fileURLWithPath: mountPath)
                    )
                    historyStore.append(record)
                    sendNotification(for: record, profileName: profile.name)
                } catch {
                    logger.error("Backup echoue pour \(profile.name): \(error.localizedDescription)")
                    notificationService.notifyFailure(profileName: profile.name, error: error.localizedDescription)
                }
            }
        }
    }

    func cancelBackup(profileId: UUID) {
        manualBackupTask?.cancel()
        backupEngine.cancelBackup(profileId: profileId)
        scheduler.cancelAll()
    }

    // MARK: - Private: Notifications

    private func sendNotification(for record: BackupRecord, profileName: String? = nil) {
        let name = profileName ?? profileStore.profile(for: record.profileId)?.name ?? "Inconnu"
        switch record.status {
        case .success:
            notificationService.notifySuccess(
                profileName: name,
                duration: record.durationSeconds,
                sizeBytes: record.sizeBytes
            )
        case .partial:
            notificationService.notifyPartial(profileName: name, failedCount: record.failedFiles.count)
        case .failed:
            notificationService.notifyFailure(profileName: name, error: "Echec de la sauvegarde")
        }
    }

    // MARK: - Private: Monitoring

    private func startMonitoring() {
        let uuids = Set(profileStore.profiles.map { $0.destinationVolumeUUID })
            .filter { !$0.isEmpty }
        guard !uuids.isEmpty else {
            logger.info("Aucun profil configure, monitoring non demarre")
            observeProfileChanges()
            return
        }
        // Pre-remplir les disques deja montes AVANT de demarrer les callbacks DA
        // FileManager est synchrone et fiable, contrairement aux callbacks DA asynchrones
        let alreadyMounted = Set(
            diskMonitor.externalVolumes()
                .map(\.uuid)
                .filter { uuids.contains($0) }
        )
        knownMountedUUIDs = alreadyMounted

        diskMonitor.start(watching: uuids)
        observeDiskChanges()
        observeProfileChanges()
        logger.info("Monitoring demarre pour \(uuids.count) UUID(s), \(alreadyMounted.count) deja monte(s)")
    }

    private func observeDiskChanges() {
        withObservationTracking {
            _ = diskMonitor.mountedVolumesByUUID
        } onChange: {
            Task { @MainActor in
                self.handleDiskChange()
                self.observeDiskChanges()
            }
        }
    }

    private func handleDiskChange() {
        let currentMounted = Set(diskMonitor.mountedVolumesByUUID.keys)
        let newlyMounted = currentMounted.subtracting(knownMountedUUIDs)
        let newlyUnmounted = knownMountedUUIDs.subtracting(currentMounted)

        knownMountedUUIDs = currentMounted

        // Disque monte → scheduler les backups auto
        for uuid in newlyMounted {
            guard let mountPath = diskMonitor.mountPoint(for: uuid) else { continue }
            let profiles = profileStore.profiles(forVolumeUUID: uuid)
                .filter { $0.autoBackupOnMount && $0.hasCompletedInitialBackup }

            guard !profiles.isEmpty else { continue }

            logger.info("Disque monte (UUID: \(uuid)): \(profiles.count) profil(s) auto")

            scheduler.scheduleBackups(
                profiles: profiles,
                mountPoint: URL(fileURLWithPath: mountPath),
                engine: backupEngine,
                onComplete: { [weak self] record in
                    guard let self else { return }
                    self.historyStore.append(record)
                    self.sendNotification(for: record)
                }
            )
        }

        // Disque demonte → annuler les backups en cours
        if !newlyUnmounted.isEmpty {
            logger.info("Disque(s) demonte(s): annulation des backups")
            scheduler.cancelAll()
        }
    }

    private func observeProfileChanges() {
        withObservationTracking {
            _ = profileStore.profiles
        } onChange: {
            Task { @MainActor in
                let uuids = Set(self.profileStore.profiles.map { $0.destinationVolumeUUID })
                    .filter { !$0.isEmpty }

                if uuids.isEmpty {
                    self.diskMonitor.stop()
                } else if !self.diskMonitor.isRunning {
                    self.diskMonitor.start(watching: uuids)
                    self.knownMountedUUIDs = Set(self.diskMonitor.mountedVolumesByUUID.keys)
                    self.observeDiskChanges()
                } else {
                    self.diskMonitor.updateWatchedUUIDs(uuids)
                    // Mettre a jour knownMountedUUIDs pour ne pas declencher de backup auto
                    // sur des disques qui etaient deja connectes avant l'ajout du profil
                    self.knownMountedUUIDs = Set(self.diskMonitor.mountedVolumesByUUID.keys)
                }

                self.observeProfileChanges()
            }
        }
    }
}
