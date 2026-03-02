# BackupBuddy

> macOS menubar app that automatically backs up your folders to external drives when you plug them in.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License MIT](https://img.shields.io/badge/license-MIT-green)

*[Version francaise](README.fr.md)*

![BackupBuddy popover](screenshots/popover.jpg)

## Features

- **Automatic backup on mount** — plug in your drive, backup starts automatically
- **Multiple independent profiles** — each profile has its own sources, destination drive, versioning settings, and trigger
- **Incremental backups** — uses rsync, only changed files are copied
- **APFS hard links** — space-efficient versioning with `--link-dest`
- **exFAT support** — full copy mode for non-APFS drives
- **Version history** — keep N versions with automatic rotation
- **Native notifications** — success, failure, partial backup alerts
- **Launch at login** — starts silently with your Mac
- **Menubar-only** — no Dock icon, lives quietly in your menubar

## Requirements

- macOS 14.0 (Sonoma) or later
- An external drive (USB, Thunderbolt, etc.)

## Installation

### Download

Download the latest `.dmg` from [Releases](https://github.com/Mathunterix/BackupBuddy-public/releases).

1. Open the DMG
2. Drag BackupBuddy to Applications
3. Launch BackupBuddy — it appears in your menubar

> **First launch:** Since BackupBuddy is not notarized by Apple, macOS will show a security warning the first time you open it. This is normal for independent open-source apps. To allow it:
> 1. Try to open BackupBuddy (it will be blocked)
> 2. Go to **System Settings > Privacy & Security**
> 3. Scroll down and click **"Open Anyway"**
>
> This is a one-time step. Alternatively, run in Terminal: `xattr -cr /Applications/BackupBuddy.app`

### Build from source

```bash
git clone https://github.com/Mathunterix/BackupBuddy-public.git
cd BackupBuddy-public
open BackupBuddy.xcodeproj
```

Build & Run (Cmd+R) in Xcode 15+.

> The app requires disabling App Sandbox (already configured) to access external drives and run rsync.

## Usage

1. Click the menubar icon, then the gear icon to open Settings
2. Create a backup profile:
   - Add source folders to back up
   - Select your external drive
   - Set the number of versions to keep
   - Enable "Auto backup on mount"
3. Run your first backup manually (required before auto-backup activates)
4. Done! Next time you plug in the drive, backup starts automatically

| Settings — Profile | Settings — Options |
|---|---|
| ![Profile](screenshots/settings-profile.jpg) | ![Options](screenshots/settings-options.jpg) |

## How it works

- **Drive detection**: Uses DiskArbitration framework to detect drives by Volume UUID (stable across renames)
- **File sync**: Runs `/usr/bin/rsync` (macOS built-in) for incremental file transfer
- **Versioning**: Creates timestamped folders (`2026-03-01_14-30-00`) for each backup
- **APFS optimization**: Uses `--link-dest` for hard links — unchanged files share disk space
- **exFAT fallback**: Full copy per version (no hard link support on exFAT)
- **Rotation**: Automatically deletes old versions beyond the configured limit

## Architecture

```
Views → AppViewModel → Services → Apple Frameworks
```

| Layer | Role |
|-------|------|
| **Views** | SwiftUI UI (MenuBarExtra popover + Settings window) |
| **AppViewModel** | Single source of truth, coordinates everything |
| **Services** | DiskMonitor, BackupEngine, BackupScheduler, RsyncProcess, NotificationService |
| **Persistence** | ProfileStore (UserDefaults), HistoryStore (JSON in Application Support) |

Zero external dependencies. 100% native Apple frameworks (SwiftUI, DiskArbitration, Foundation, ServiceManagement, UserNotifications).

## Privacy & Security

- **No network access** — everything stays local on your Mac
- **No telemetry or analytics** — zero tracking
- **Read-only on sources** — rsync reads your source folders, writes only to the external drive
- **No sandbox** — required for `/Volumes` access and rsync execution

## Building the DMG

```bash
brew install create-dmg
./scripts/build-dmg.sh
# Output: build/BackupBuddy-<version>.dmg
```

## License

MIT — see [LICENSE](LICENSE)

## Contributing

Pull requests welcome. Please open an issue first to discuss changes.
