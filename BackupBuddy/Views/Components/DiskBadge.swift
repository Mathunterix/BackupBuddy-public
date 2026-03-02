import SwiftUI

struct DiskBadge: View {
    let format: String

    private var info: FormatInfo {
        FormatInfo.from(format)
    }

    var body: some View {
        if !format.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: info.icon)
                    .font(.caption2)
                Text(info.label)
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            .help(info.tooltip)
        }
    }
}

// MARK: - FormatInfo

private struct FormatInfo {
    let label: String
    let icon: String
    let tooltip: String

    static func from(_ format: String) -> FormatInfo {
        let lowered = format.lowercased()

        if lowered.contains("apfs") {
            return FormatInfo(
                label: "APFS — optimise",
                icon: "bolt.fill",
                tooltip: "APFS supporte les hardlinks : les fichiers inchanges ne prennent pas d'espace supplementaire entre les versions."
            )
        }

        if lowered.contains("hfs") || lowered.contains("mac os") || lowered.contains("journaled") {
            return FormatInfo(
                label: "HFS+ — optimise",
                icon: "bolt.fill",
                tooltip: "HFS+ supporte les hardlinks : les fichiers inchanges ne prennent pas d'espace supplementaire entre les versions."
            )
        }

        if lowered.contains("exfat") {
            return FormatInfo(
                label: "exFAT — copie complete",
                icon: "doc.on.doc",
                tooltip: "exFAT ne supporte pas les hardlinks : chaque version est une copie complete. Compatible Windows et macOS."
            )
        }

        if lowered.contains("fat") {
            return FormatInfo(
                label: "FAT — copie complete",
                icon: "doc.on.doc",
                tooltip: "FAT ne supporte pas les hardlinks : chaque version est une copie complete."
            )
        }

        return FormatInfo(
            label: format,
            icon: "internaldrive",
            tooltip: "Format : \(format)"
        )
    }
}
