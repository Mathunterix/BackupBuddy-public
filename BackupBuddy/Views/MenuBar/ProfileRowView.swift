import SwiftUI

struct ProfileRowView: View {
    @Environment(AppViewModel.self) private var appVM
    let profile: BackupProfile

    private enum Constants {
        static let staleThreshold: TimeInterval = 7 * 24 * 3600 // 7 jours
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                statusDot
                    .frame(width: 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.system(size: 13, weight: .medium))
                    subtitleText
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                Spacer()

                actionButton
            }

            // Progression si backup en cours
            if case .syncing(let progress) = currentState {
                ProgressRowView(progress: progress, profileId: profile.id)
                    .padding(.leading, 20)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - State

    private var currentState: BackupState {
        appVM.backupEngine.state(for: profile.id)
    }

    // MARK: - Status Dot

    @ViewBuilder
    private var statusDot: some View {
        let info = dotInfo
        if info.isSpinner {
            ProgressView()
                .controlSize(.small)
        } else {
            Circle()
                .fill(info.color)
                .frame(width: 8, height: 8)
        }
    }

    private var dotInfo: (color: Color, isSpinner: Bool) {
        switch currentState {
        case .preparing:
            return (.blue, true)
        case .syncing:
            return (.blue, true)
        case .completed(let record):
            switch record.status {
            case .success: return (.green, false)
            case .partial: return (.orange, false)
            case .failed: return (.red, false)
            }
        case .failed:
            return (.red, false)
        case .idle:
            if !appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID) {
                return (.gray, false)
            }
            if let lastRecord = appVM.historyStore.lastRecord(for: profile.id) {
                switch lastRecord.status {
                case .failed: return (.red, false)
                case .partial: return (.orange, false)
                case .success:
                    if Date().timeIntervalSince(lastRecord.timestamp) > Constants.staleThreshold {
                        return (.orange, false)
                    }
                    return (.green, false)
                }
            }
            return (.gray, false)
        }
    }

    // MARK: - Subtitle

    private var subtitleText: some View {
        Group {
            switch currentState {
            case .preparing:
                Text("Preparation...")
            case .syncing(let progress):
                Text("Source \(progress.sourcesDescription)")
            case .completed(let record):
                Text("\(Self.relativeDate(record.timestamp)) · \(Self.formattedSize(record.sizeBytes))")
            case .failed(let error):
                Text(error.localizedDescription)
                    .foregroundStyle(.red)
            case .idle:
                if !appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID) {
                    Text("Disque non connecte")
                } else if let lastRecord = appVM.historyStore.lastRecord(for: profile.id) {
                    Text("\(Self.relativeDate(lastRecord.timestamp)) · \(Self.formattedSize(lastRecord.sizeBytes))")
                } else {
                    Text("Jamais sauvegarde")
                }
            }
        }
    }

    // MARK: - Action Button

    private var actionButton: some View {
        Group {
            switch currentState {
            case .preparing, .syncing:
                Button {
                    appVM.cancelBackup(profileId: profile.id)
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 10))
                }
                .buttonStyle(.borderless)
            default:
                Button {
                    appVM.startManualBackup(profile: profile)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10))
                }
                .buttonStyle(.borderless)
                .disabled(!appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID) || appVM.isBackingUp)
            }
        }
    }

    // MARK: - Formatters

    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private static let byteCountFormatter = ByteCountFormatter()

    private static func relativeDate(_ date: Date) -> String {
        relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }

    private static func formattedSize(_ bytes: Int64) -> String {
        byteCountFormatter.string(fromByteCount: bytes)
    }
}
