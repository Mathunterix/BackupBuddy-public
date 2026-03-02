import Foundation
import os

@Observable @MainActor
final class ProfileStore {
    private(set) var profiles: [BackupProfile] = []

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "ProfileStore")

    init() {
        load()
    }

    func add(_ profile: BackupProfile) {
        profiles.append(profile)
        save()
        logger.info("Profil ajoute : \(profile.name)")
    }

    func update(_ profile: BackupProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else {
            logger.warning("Profil introuvable pour update : \(profile.id)")
            return
        }
        profiles[index] = profile
        save()
        logger.info("Profil mis a jour : \(profile.name)")
    }

    func delete(_ profile: BackupProfile) {
        profiles.removeAll { $0.id == profile.id }
        save()
        logger.info("Profil supprime : \(profile.name)")
    }

    func profile(for id: UUID) -> BackupProfile? {
        profiles.first { $0.id == id }
    }

    func profiles(forVolumeUUID uuid: String) -> [BackupProfile] {
        profiles.filter { $0.destinationVolumeUUID == uuid && $0.isEnabled }
    }

    // MARK: - Private

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: UserDefaultsKey.backupProfiles.rawValue) else {
            logger.info("Aucun profil sauvegarde")
            return
        }
        do {
            profiles = try JSONDecoder().decode([BackupProfile].self, from: data)
            logger.info("Charge \(self.profiles.count) profil(s)")
        } catch {
            logger.error("Erreur chargement profils : \(error.localizedDescription)")
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(profiles)
            UserDefaults.standard.set(data, forKey: UserDefaultsKey.backupProfiles.rawValue)
            logger.debug("Sauvegarde \(self.profiles.count) profil(s)")
        } catch {
            logger.error("Erreur sauvegarde profils : \(error.localizedDescription)")
        }
    }
}

private enum UserDefaultsKey: String {
    case backupProfiles
}
