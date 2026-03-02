import SwiftUI

struct ProfileDetailView: View {
    @Environment(AppViewModel.self) private var appVM
    @State private var profile: BackupProfile
    @State private var showSourcePicker = false
    @State private var newExclusion = ""
    @State private var showHistory = false

    init(profile: BackupProfile) {
        _profile = State(initialValue: profile)
    }

    var body: some View {
        Form {
            nameSection
            sourcesSection
            destinationSection
            triggerSection
            versioningSection
            exclusionsSection
            historySection
        }
        .formStyle(.grouped)
        .onChange(of: profile) { _, newValue in
            appVM.profileStore.update(newValue)
        }
        .fileImporter(
            isPresented: $showSourcePicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls {
                    let path = url.path
                    if !profile.sources.contains(path) {
                        profile.sources.append(path)
                    }
                }
            }
        }
    }

    // MARK: - Nom + Actions

    private var nameSection: some View {
        Section {
            TextField("Nom du profil", text: $profile.name)
                .labelsHidden()
                .font(.title3.weight(.medium))
                .textFieldStyle(.plain)

            HStack {
                Button {
                    appVM.startManualBackup(profile: profile)
                } label: {
                    Label("Lancer la sauvegarde", systemImage: "play.fill")
                }
                .disabled(!canBackupThisProfile)

                if appVM.isBackingUp {
                    Button(role: .destructive) {
                        appVM.cancelBackup(profileId: profile.id)
                    } label: {
                        Label("Annuler", systemImage: "stop.fill")
                    }
                }
            }
        }
    }

    private var canBackupThisProfile: Bool {
        profile.isEnabled
            && !appVM.isBackingUp
            && !profile.sources.isEmpty
            && !profile.destinationVolumeUUID.isEmpty
            && appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID)
    }

    // MARK: - Sources

    private var sourcesSection: some View {
        Section("Dossiers sources") {
            if profile.sources.isEmpty {
                Text("Aucun dossier source")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(profile.sources, id: \.self) { source in
                    HStack {
                        Image(systemName: "folder")
                            .foregroundStyle(.secondary)
                        Text(source)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.head)
                        Spacer()
                        Button {
                            profile.sources.removeAll { $0 == source }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Button("Ajouter un dossier") {
                showSourcePicker = true
            }
        }
    }

    // MARK: - Destination

    private var destinationSection: some View {
        Section("Destination") {
            if !profile.destinationVolumeName.isEmpty {
                HStack {
                    Image(systemName: "externaldrive")
                    Text(profile.destinationVolumeName)
                    Spacer()
                    DiskBadge(format: profile.destinationVolumeFormat)
                    if appVM.diskMonitor.isMounted(volumeUUID: profile.destinationVolumeUUID) {
                        Text("Connecte")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Text("Deconnecte")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .onAppear {
                    if profile.destinationVolumeFormat.isEmpty,
                       let volume = appVM.diskMonitor.externalVolumes().first(where: { $0.uuid == profile.destinationVolumeUUID }) {
                        profile.destinationVolumeFormat = volume.format
                    }
                }
            }

            Picker("Disque", selection: $profile.destinationVolumeUUID) {
                Text("Choisir un disque").tag("")
                ForEach(appVM.diskMonitor.externalVolumes()) { volume in
                    Text(volume.name).tag(volume.uuid)
                }
            }
            .onChange(of: profile.destinationVolumeUUID) { _, uuid in
                if let volume = appVM.diskMonitor.externalVolumes().first(where: { $0.uuid == uuid }) {
                    profile.destinationVolumeName = volume.name
                    profile.destinationVolumeFormat = volume.format
                }
            }

            TextField("Sous-dossier", text: $profile.destinationSubpath)
        }
    }

    // MARK: - Trigger

    private var triggerSection: some View {
        Section("Declencheur") {
            Toggle("Sauvegarder automatiquement quand le disque est branche", isOn: $profile.autoBackupOnMount)
            Toggle("Profil actif", isOn: $profile.isEnabled)
        }
    }

    // MARK: - Versioning

    private var versioningSection: some View {
        Section("Versions") {
            Stepper("Garder \(profile.maxVersions) version(s)", value: $profile.maxVersions, in: 1...20)
        }
    }

    // MARK: - Exclusions

    private var exclusionsSection: some View {
        Section("Exclusions") {
            ForEach(profile.exclusions, id: \.self) { exclusion in
                HStack {
                    Text(exclusion)
                        .font(.system(size: 12, design: .monospaced))
                    Spacer()
                    Button {
                        profile.exclusions.removeAll { $0 == exclusion }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                }
            }
            HStack {
                TextField("Nouveau pattern", text: $newExclusion)
                    .font(.system(size: 12, design: .monospaced))
                Button("Ajouter") {
                    let trimmed = newExclusion.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty, !profile.exclusions.contains(trimmed) else { return }
                    profile.exclusions.append(trimmed)
                    newExclusion = ""
                }
                .disabled(newExclusion.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Historique

    private var historySection: some View {
        Section {
            DisclosureGroup("Historique des sauvegardes", isExpanded: $showHistory) {
                HistoryView(profileId: profile.id)
                    .frame(minHeight: 100, maxHeight: 200)
            }
        }
    }
}
