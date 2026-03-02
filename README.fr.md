# BackupBuddy

> App macOS menubar qui sauvegarde automatiquement vos dossiers sur un disque externe quand vous le branchez.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License MIT](https://img.shields.io/badge/license-MIT-green)

*[English version](README.md)*

![BackupBuddy popover](screenshots/popover.jpg)

## Fonctionnalites

- **Backup automatique au branchement** — branchez votre disque, le backup demarre tout seul
- **Profils independants multiples** — chaque profil a ses propres sources, disque de destination, parametres de versioning et declencheur
- **Sauvegardes incrementales** — utilise rsync, seuls les fichiers modifies sont copies
- **Hard links APFS** — versioning economique en espace disque avec `--link-dest`
- **Support exFAT** — copie complete pour les disques non-APFS
- **Historique de versions** — gardez N versions avec rotation automatique
- **Notifications natives** — alertes de succes, echec, backup partiel
- **Lancement au demarrage** — demarre silencieusement avec votre Mac
- **Menubar uniquement** — pas d'icone dans le Dock, vit discretement dans la barre de menus

## Prerequis

- macOS 14.0 (Sonoma) ou ulterieur
- Un disque externe (USB, Thunderbolt, etc.)

## Installation

### Telecharger

Telechargez le dernier `.dmg` depuis les [Releases](https://github.com/Mathunterix/BackupBuddy-public/releases).

1. Ouvrez le DMG
2. Glissez BackupBuddy dans Applications
3. Lancez BackupBuddy — il apparait dans la barre de menus

> **Premier lancement :** BackupBuddy n'est pas notarise par Apple, macOS affichera un avertissement de securite au premier lancement. C'est normal pour les apps open source independantes. Pour l'autoriser :
> 1. Essayez d'ouvrir BackupBuddy (il sera bloque)
> 2. Allez dans **Reglages systeme > Confidentialite et securite**
> 3. Scrollez et cliquez **"Ouvrir quand meme"**
>
> C'est une etape unique. Sinon, dans le Terminal : `xattr -cr /Applications/BackupBuddy.app`

### Compiler depuis les sources

```bash
git clone https://github.com/Mathunterix/BackupBuddy-public.git
cd BackupBuddy-public
open BackupBuddy.xcodeproj
```

Build & Run (Cmd+R) dans Xcode 15+.

> L'app necessite la desactivation de l'App Sandbox (deja configure) pour acceder aux disques externes et executer rsync.

## Utilisation

1. Cliquez sur l'icone dans la barre de menus, puis sur l'icone engrenage pour ouvrir les Reglages
2. Creez un profil de sauvegarde :
   - Ajoutez les dossiers a sauvegarder
   - Selectionnez votre disque externe
   - Definissez le nombre de versions a conserver
   - Activez "Backup auto au branchement"
3. Lancez votre premier backup manuellement (requis avant l'activation du backup auto)
4. C'est tout ! La prochaine fois que vous branchez le disque, le backup demarre automatiquement

| Reglages — Profil | Reglages — Options |
|---|---|
| ![Profil](screenshots/settings-profile.jpg) | ![Options](screenshots/settings-options.jpg) |

## Comment ca marche

- **Detection de disque** : utilise le framework DiskArbitration pour identifier les disques par Volume UUID (stable meme apres renommage)
- **Sync de fichiers** : execute `/usr/bin/rsync` (integre a macOS) pour un transfert incremental
- **Versioning** : cree des dossiers horodates (`2026-03-01_14-30-00`) pour chaque backup
- **Optimisation APFS** : utilise `--link-dest` pour les hard links — les fichiers inchanges partagent l'espace disque
- **Fallback exFAT** : copie complete par version (pas de support hard links sur exFAT)
- **Rotation** : supprime automatiquement les anciennes versions au-dela de la limite configuree

## Architecture

```
Views → AppViewModel → Services → Frameworks Apple
```

| Couche | Role |
|--------|------|
| **Views** | Interface SwiftUI (popover MenuBarExtra + fenetre Reglages) |
| **AppViewModel** | Source de verite unique, coordonne tout |
| **Services** | DiskMonitor, BackupEngine, BackupScheduler, RsyncProcess, NotificationService |
| **Persistence** | ProfileStore (UserDefaults), HistoryStore (JSON dans Application Support) |

Zero dependance externe. 100% frameworks natifs Apple (SwiftUI, DiskArbitration, Foundation, ServiceManagement, UserNotifications).

## Vie privee et securite

- **Aucun acces reseau** — tout reste en local sur votre Mac
- **Aucune telemetrie** — zero tracking
- **Lecture seule sur les sources** — rsync lit vos dossiers sources, ecrit uniquement sur le disque externe
- **Pas de sandbox** — necessaire pour l'acces a `/Volumes` et l'execution de rsync

## Generer le DMG

```bash
brew install create-dmg
./scripts/build-dmg.sh
# Resultat : build/BackupBuddy-<version>.dmg
```

## Licence

MIT — voir [LICENSE](LICENSE)

## Contribuer

Les pull requests sont les bienvenues. Merci d'ouvrir une issue pour discuter des changements avant de soumettre.
