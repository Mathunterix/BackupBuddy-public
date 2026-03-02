import SwiftUI

struct ProgressRowView: View {
    @Environment(AppViewModel.self) private var appVM
    let progress: BackupProgress
    let profileId: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: progress.overallProgress)
                .progressViewStyle(.linear)

            HStack {
                if !progress.currentFile.isEmpty {
                    Text(progress.currentFile)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Text("\(Int(progress.overallProgress * 100))%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
    }
}
