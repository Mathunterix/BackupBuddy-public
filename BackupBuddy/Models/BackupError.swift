import Foundation

enum BackupError: LocalizedError {
    case diskNotMounted(volumeName: String)
    case diskFull(available: Int64, required: Int64)
    case rsyncFailed(exitCode: Int32, stderr: String)
    case rsyncPartial(failedFiles: [String])
    case sourceNotFound(path: String)
    case cancelled
    case permissionDenied(path: String)

    var errorDescription: String? {
        switch self {
        case .diskNotMounted(let volumeName):
            return "Le disque \"\(volumeName)\" n'est pas connecte"
        case .diskFull:
            return "Espace disque insuffisant"
        case .rsyncFailed(let exitCode, _):
            return "rsync a echoue (code \(exitCode))"
        case .rsyncPartial(let failedFiles):
            return "Sauvegarde partielle : \(failedFiles.count) fichier(s) en erreur"
        case .sourceNotFound(let path):
            return "Dossier source introuvable : \(path)"
        case .cancelled:
            return "Sauvegarde annulee"
        case .permissionDenied(let path):
            return "Acces refuse : \(path)"
        }
    }

    var isCancelled: Bool {
        if case .cancelled = self { return true }
        return false
    }

    var recoverySuggestion: String? {
        switch self {
        case .diskNotMounted:
            return "Branchez le disque et reessayez"
        case .diskFull(let available, let required):
            let formatter = ByteCountFormatter()
            let availableStr = formatter.string(fromByteCount: available)
            let requiredStr = formatter.string(fromByteCount: required)
            return "Disponible : \(availableStr), requis : \(requiredStr). Liberez de l'espace ou reduisez le nombre de versions"
        case .rsyncFailed(_, let stderr):
            return stderr.isEmpty ? "Verifiez que le disque est accessible" : stderr
        case .rsyncPartial:
            return "Certains fichiers n'ont pas pu etre copies. Verifiez les permissions"
        case .sourceNotFound:
            return "Verifiez que le dossier existe et mettez a jour le profil"
        case .cancelled:
            return nil
        case .permissionDenied:
            return "Verifiez les permissions d'acces au dossier dans Reglages > Confidentialite"
        }
    }
}
