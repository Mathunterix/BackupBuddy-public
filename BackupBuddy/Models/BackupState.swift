import Foundation

enum BackupState {
    case idle
    case preparing
    case syncing(BackupProgress)
    case completed(BackupRecord)
    case failed(BackupError)
}
