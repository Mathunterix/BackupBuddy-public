import DiskArbitration
import Foundation
import os

// MARK: - Constante partagee (hors classe pour eviter @MainActor)

private let daRunLoopMode = CFRunLoopMode.defaultMode.rawValue

// MARK: - C Callbacks (fonctions libres, pas de closures)

private func diskAppearedImpl(_ disk: DADisk?, _ context: UnsafeMutableRawPointer?) {
    guard let disk, let context else { return }
    let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
    if Thread.isMainThread {
        MainActor.assumeIsolated {
            monitor.handleDiskAppeared(disk)
        }
    } else {
        Task { @MainActor in
            monitor.handleDiskAppeared(disk)
        }
    }
}

private func diskDescriptionChangedImpl(_ disk: DADisk?, _ changedKeys: CFArray?, _ context: UnsafeMutableRawPointer?) {
    guard let disk, let context else { return }
    let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
    if Thread.isMainThread {
        MainActor.assumeIsolated {
            monitor.handleDiskAppeared(disk)
        }
    } else {
        Task { @MainActor in
            monitor.handleDiskAppeared(disk)
        }
    }
}

private func diskDisappearedImpl(_ disk: DADisk?, _ context: UnsafeMutableRawPointer?) {
    guard let disk, let context else { return }
    let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
    if Thread.isMainThread {
        MainActor.assumeIsolated {
            monitor.handleDiskDisappeared(disk)
        }
    } else {
        Task { @MainActor in
            monitor.handleDiskDisappeared(disk)
        }
    }
}

// MARK: - Helpers

private func extractVolumeUUID(from description: NSDictionary) -> String? {
    guard let uuidValue = description[kDADiskDescriptionVolumeUUIDKey] else { return nil }
    // swiftlint:disable:next force_cast — DiskArbitration garantit CFUUID pour cette cle
    let cfUUID = uuidValue as! CFUUID
    let uuidString = CFUUIDCreateString(kCFAllocatorDefault, cfUUID)
    return uuidString as String?
}

private func extractMountPoint(from description: NSDictionary) -> String? {
    guard let url = description[kDADiskDescriptionVolumePathKey] as? URL else { return nil }
    return url.path
}

private func extractVolumeName(from description: NSDictionary) -> String {
    description[kDADiskDescriptionVolumeNameKey] as? String ?? "Inconnu"
}

// MARK: - DiskMonitor

@Observable @MainActor
final class DiskMonitor {

    /// Disques montes surveilles : uuid -> mountPoint
    private(set) var mountedVolumesByUUID: [String: String] = [:]

    @ObservationIgnored
    private var watchedUUIDs: Set<String> = []

    @ObservationIgnored
    private(set) var isRunning = false

    @ObservationIgnored
    private var session: DASession?

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "DiskMonitor")

    deinit {
        if let session {
            DASessionUnscheduleFromRunLoop(session, CFRunLoopGetMain(), daRunLoopMode)
        }
    }

    // MARK: - Controle

    func start(watching uuids: Set<String>) {
        stop()
        watchedUUIDs = uuids

        guard let newSession = DASessionCreate(kCFAllocatorDefault) else {
            logger.error("Impossible de creer la DASession")
            return
        }
        session = newSession

        let context = Unmanaged.passUnretained(self).toOpaque()

        // Enregistrer AVANT le scheduling (ordre critique)
        DARegisterDiskAppearedCallback(newSession, nil, diskAppearedImpl, context)
        DARegisterDiskDescriptionChangedCallback(newSession, nil, nil, diskDescriptionChangedImpl, context)
        DARegisterDiskDisappearedCallback(newSession, nil, diskDisappearedImpl, context)

        // Activer sur le main run loop
        DASessionScheduleWithRunLoop(newSession, CFRunLoopGetMain(), daRunLoopMode)
        isRunning = true

        logger.info("Demarre — surveillance de \(uuids.count) UUID(s)")
    }

    func stop() {
        guard let session else { return }
        DASessionUnscheduleFromRunLoop(session, CFRunLoopGetMain(), daRunLoopMode)
        self.session = nil
        isRunning = false
        mountedVolumesByUUID = [:]
        logger.info("Arrete")
    }

    func updateWatchedUUIDs(_ uuids: Set<String>) {
        let newUUIDs = uuids.subtracting(watchedUUIDs)
        watchedUUIDs = uuids
        mountedVolumesByUUID = mountedVolumesByUUID.filter { uuids.contains($0.key) }

        // Scanner les volumes deja montes pour les nouveaux UUIDs
        guard !newUUIDs.isEmpty else { return }
        for volume in externalVolumes() where newUUIDs.contains(volume.uuid) {
            mountedVolumesByUUID[volume.uuid] = volume.mountPoint
            logger.info("Volume deja monte detecte: \(volume.name) (UUID: \(volume.uuid))")
        }
    }

    // MARK: - Handlers

    func handleDiskAppeared(_ disk: DADisk) {
        guard let descRef = DADiskCopyDescription(disk) else { return }
        let description = descRef as NSDictionary

        guard let uuid = extractVolumeUUID(from: description),
              watchedUUIDs.contains(uuid) else { return }

        guard let mountPoint = extractMountPoint(from: description) else {
            logger.debug("Volume \(uuid) apparu mais pas encore monte")
            return
        }

        let name = extractVolumeName(from: description)
        mountedVolumesByUUID[uuid] = mountPoint
        logger.info("Monte : \(name) → \(mountPoint) (UUID: \(uuid))")
    }

    func handleDiskDisappeared(_ disk: DADisk) {
        guard let descRef = DADiskCopyDescription(disk) else { return }
        let description = descRef as NSDictionary

        guard let uuid = extractVolumeUUID(from: description),
              watchedUUIDs.contains(uuid) else { return }

        let name = extractVolumeName(from: description)
        mountedVolumesByUUID.removeValue(forKey: uuid)
        logger.info("Demonte : \(name) (UUID: \(uuid))")
    }

    // MARK: - API publique

    func isMounted(volumeUUID: String) -> Bool {
        mountedVolumesByUUID[volumeUUID] != nil
    }

    func mountPoint(for volumeUUID: String) -> String? {
        mountedVolumesByUUID[volumeUUID]
    }

    // MARK: - Volumes externes (pour le picker Settings)

    /// Liste tous les volumes externes montes, independamment du monitoring.
    /// Utilise FileManager (pas DiskArbitration) pour etre disponible sans profils.
    func externalVolumes() -> [ExternalVolume] {
        let keys: [URLResourceKey] = [
            .volumeNameKey, .volumeUUIDStringKey,
            .volumeIsRemovableKey, .volumeIsInternalKey,
            .volumeLocalizedFormatDescriptionKey,
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) else {
            return []
        }

        return urls.compactMap { url -> ExternalVolume? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }

            // Garder uniquement les volumes externes ou removable
            let isInternal = values.volumeIsInternal ?? true
            let isRemovable = values.volumeIsRemovable ?? false
            guard !isInternal || isRemovable else { return nil }

            guard let uuid = values.volumeUUIDString, !uuid.isEmpty else { return nil }

            let name = values.volumeName ?? url.lastPathComponent
            let format = values.volumeLocalizedFormatDescription ?? ""
            return ExternalVolume(uuid: uuid, name: name, mountPoint: url.path, format: format)
        }
    }
}

// MARK: - ExternalVolume

struct ExternalVolume: Identifiable {
    let uuid: String
    let name: String
    let mountPoint: String
    let format: String

    var id: String { uuid }
}
