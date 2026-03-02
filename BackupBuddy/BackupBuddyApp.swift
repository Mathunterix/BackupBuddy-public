import SwiftUI

@main
struct BackupBuddyApp: App {
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(viewModel)
        } label: {
            Image(systemName: viewModel.menuBarIcon)
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(
                    .variableColor.iterative.reversing,
                    isActive: viewModel.isBackingUp
                )
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(viewModel)
        }
    }
}
