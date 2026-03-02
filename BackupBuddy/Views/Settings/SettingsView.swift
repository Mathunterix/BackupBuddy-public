import SwiftUI

struct SettingsView: View {
    @Environment(AppViewModel.self) private var appVM
    @State private var selectedProfileId: UUID?
    @State private var showDeleteConfirmation = false

    private enum SidebarItem: Hashable {
        case general
        case profile(UUID)
    }

    @State private var selectedItem: SidebarItem? = .general

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detailView
        }
        .frame(minWidth: 520, idealWidth: 640, minHeight: 380, idealHeight: 480)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selectedItem) {
            Section {
                Label("General", systemImage: "gear")
                    .tag(SidebarItem.general)
            }

            Section("Profils") {
                ForEach(appVM.profileStore.profiles) { profile in
                    Label(profile.name.isEmpty ? "Nouveau profil" : profile.name, systemImage: "externaldrive")
                        .tag(SidebarItem.profile(profile.id))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 0) {
                Button {
                    addProfile()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)

                Button {
                    showDeleteConfirmation = true
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(.borderless)
                .disabled(selectedProfileForDeletion == nil)

                Spacer()
            }
            .padding(8)
        }
        .alert("Supprimer le profil ?", isPresented: $showDeleteConfirmation) {
            Button("Annuler", role: .cancel) { }
            Button("Supprimer", role: .destructive) {
                deleteSelectedProfile()
            }
        } message: {
            if let profile = selectedProfileForDeletion {
                Text("Le profil \"\(profile.name)\" sera supprime. Les sauvegardes existantes sur le disque ne seront pas affectees.")
            }
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailView: some View {
        switch selectedItem {
        case .general, .none:
            GeneralSettingsView()
        case .profile(let id):
            if let profile = appVM.profileStore.profile(for: id) {
                ProfileDetailView(profile: profile)
                    .id(id)
            } else {
                Text("Profil introuvable")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Actions

    private func addProfile() {
        let profile = BackupProfile(name: "Nouveau profil")
        appVM.profileStore.add(profile)
        selectedItem = .profile(profile.id)
    }

    private var selectedProfileForDeletion: BackupProfile? {
        guard case .profile(let id) = selectedItem else { return nil }
        return appVM.profileStore.profile(for: id)
    }

    private func deleteSelectedProfile() {
        guard let profile = selectedProfileForDeletion else { return }
        appVM.profileStore.delete(profile)
        appVM.historyStore.clearRecords(for: profile.id)
        selectedItem = .general
    }
}
