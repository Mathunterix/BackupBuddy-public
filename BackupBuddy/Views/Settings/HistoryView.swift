import SwiftUI

struct HistoryView: View {
    @Environment(AppViewModel.self) private var appVM
    let profileId: UUID

    var body: some View {
        let records = appVM.historyStore.records(for: profileId)

        if records.isEmpty {
            ContentUnavailableView(
                "Aucun historique",
                systemImage: "clock",
                description: Text("Les sauvegardes apparaitront ici.")
            )
        } else {
            List(records) { record in
                HStack {
                    statusIcon(for: record.status)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.folderName)
                            .font(.system(size: 12, design: .monospaced))
                        HStack(spacing: 8) {
                            Text(Self.formattedDuration(record.durationSeconds))
                            Text("·")
                            Text(Self.formattedSize(record.sizeBytes))
                            Text("·")
                            Text("\(record.sourcesCount) source(s)")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private func statusIcon(for status: BackupRecord.Status) -> some View {
        switch status {
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .partial:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        }
    }

    private static func formattedDuration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        if minutes > 0 {
            return "\(minutes)m \(secs)s"
        }
        return "\(secs)s"
    }

    private static let byteCountFormatter = ByteCountFormatter()

    private static func formattedSize(_ bytes: Int64) -> String {
        byteCountFormatter.string(fromByteCount: bytes)
    }
}
