import Foundation
import UserNotifications
import os

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {

    @ObservationIgnored
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "NotificationService")

    private enum Constants {
        static let categoryBackupComplete = "BACKUP_COMPLETE"
        static let categoryBackupFailed = "BACKUP_FAILED"
        static let actionShowHistory = "SHOW_HISTORY"
    }

    func setup() async {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let showHistory = UNNotificationAction(
            identifier: Constants.actionShowHistory,
            title: "Voir l'historique",
            options: [.foreground]
        )

        let completeCategory = UNNotificationCategory(
            identifier: Constants.categoryBackupComplete,
            actions: [showHistory],
            intentIdentifiers: []
        )
        let failedCategory = UNNotificationCategory(
            identifier: Constants.categoryBackupFailed,
            actions: [showHistory],
            intentIdentifiers: []
        )

        center.setNotificationCategories([completeCategory, failedCategory])

        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            logger.info("Permission notifications : \(granted)")
        } catch {
            logger.error("Erreur permission notifications : \(error.localizedDescription)")
        }
    }

    func notifySuccess(profileName: String, duration: TimeInterval, sizeBytes: Int64) {
        let content = UNMutableNotificationContent()
        content.title = "Sauvegarde terminee"
        let formatter = ByteCountFormatter()
        content.body = "\(profileName) — \(Int(duration))s — \(formatter.string(fromByteCount: sizeBytes))"
        content.sound = .default
        content.categoryIdentifier = Constants.categoryBackupComplete

        send(content)
    }

    func notifyFailure(profileName: String, error: String) {
        let content = UNMutableNotificationContent()
        content.title = "Erreur de sauvegarde"
        content.body = "\(profileName) — \(error)"
        content.sound = .defaultCritical
        content.categoryIdentifier = Constants.categoryBackupFailed

        send(content)
    }

    func notifyPartial(profileName: String, failedCount: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Sauvegarde partielle"
        content.body = "\(profileName) — \(failedCount) fichier(s) en erreur"
        content.sound = .default
        content.categoryIdentifier = Constants.categoryBackupFailed

        send(content)
    }

    // MARK: - Private

    private func send(_ content: UNMutableNotificationContent) {
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            if let error {
                Task { @MainActor in
                    self?.logger.error("Erreur envoi notification : \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
