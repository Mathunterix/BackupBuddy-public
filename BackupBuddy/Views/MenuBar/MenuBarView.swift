import SwiftUI

struct MenuBarView: View {
    @Environment(AppViewModel.self) private var appVM
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if appVM.profileStore.profiles.isEmpty {
                emptyState
            } else {
                profileList
            }

            Divider()
            footer
        }
        .frame(width: 320)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("BackupBuddy")
                .font(.headline)
            Spacer()
            Button {
                openSettingsWindow()
            } label: {
                Image(systemName: "gear")
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "externaldrive.badge.plus")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("Aucun profil configure")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                openSettingsWindow()
            } label: {
                Text("Configurer")
                    .font(.subheadline)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Profile List

    private var profileList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(appVM.profileStore.profiles) { profile in
                    ProfileRowView(profile: profile)
                    if profile.id != appVM.profileStore.profiles.last?.id {
                        Divider()
                            .padding(.leading, 36)
                    }
                }
            }
        }
        .frame(maxHeight: 300)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Button {
                appVM.backupAll()
            } label: {
                Label("Tout sauvegarder", systemImage: "arrow.clockwise")
                    .font(.subheadline)
            }
            .buttonStyle(.borderless)
            .disabled(!canBackupAll)

            Spacer()

            Button("Quitter") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func openSettingsWindow() {
        NSApp.activate()
        openSettings()
    }

    private var canBackupAll: Bool {
        !appVM.isBackingUp
            && appVM.profileStore.profiles.contains { profile in
                profile.isEnabled
                    && appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID)
            }
    }
}
