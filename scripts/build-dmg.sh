#!/bin/bash
# build-dmg.sh — Build BackupBuddy.app et creer un DMG installable
#
# Usage :
#   ./scripts/build-dmg.sh
#
# Prerequis :
#   - Xcode et xcodebuild installes
#   - create-dmg installe (brew install create-dmg)
#   - Executer depuis la racine du projet (ou BackupBuddy.xcodeproj est)

set -euo pipefail

# --- Configuration ---
APP_NAME="BackupBuddy"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
DERIVED_DATA="$BUILD_DIR/derived"
APP_PATH="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"

# Verifier que le projet existe
if [ ! -d "$PROJECT_DIR/$APP_NAME.xcodeproj" ]; then
    echo "Erreur : $APP_NAME.xcodeproj introuvable dans $PROJECT_DIR"
    echo "Executer ce script depuis la racine du projet."
    exit 1
fi

echo "=== Build $APP_NAME ==="
echo ""

# --- 1. Clean ---
echo "--- Nettoyage du build precedent..."
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# --- 2. Build Release ---
echo "--- Build Release..."
xcodebuild \
    -project "$PROJECT_DIR/$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    build \
    2>&1 | tail -5

# Verifier que le .app existe
if [ ! -d "$APP_PATH" ]; then
    echo "Erreur : $APP_PATH introuvable apres le build"
    exit 1
fi
echo "--- Build OK : $APP_PATH"

# Lire la version depuis le .app compile (resout les variables Xcode)
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
echo "--- Version : $VERSION"

# --- 3. Creer le DMG ---
echo "--- Creation du DMG..."

# Verifier que create-dmg est installe
if ! command -v create-dmg &>/dev/null; then
    echo "Erreur : create-dmg non installe"
    echo "Installer avec : brew install create-dmg"
    exit 1
fi

# Preparer le dossier source pour le DMG (uniquement le .app)
TMP_DIR=$(mktemp -d)
cp -R "$APP_PATH" "$TMP_DIR/"

# Supprimer un DMG existant si present
rm -f "$DMG_PATH"

# Creer le DMG avec create-dmg (layout pro : app a gauche, Applications a droite)
# Note : create-dmg retourne exit code 2 quand le DMG est cree mais que le
# background image n'est pas fournie — c'est normal, on l'ignore.
create-dmg \
    --volname "$APP_NAME" \
    --window-pos 200 120 \
    --window-size 500 320 \
    --icon-size 80 \
    --icon "$APP_NAME.app" 125 175 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 375 175 \
    --no-internet-enable \
    "$DMG_PATH" \
    "$TMP_DIR/" \
    || true

# Nettoyage
rm -rf "$TMP_DIR"

# Verifier que le DMG a bien ete cree
if [ ! -f "$DMG_PATH" ]; then
    echo "Erreur : DMG non cree"
    exit 1
fi

# --- 4. Resultat ---
DMG_SIZE=$(du -h "$DMG_PATH" | cut -f1)
echo ""
echo "=== DMG cree avec succes ==="
echo "  Fichier : $DMG_PATH"
echo "  Taille  : $DMG_SIZE"
echo ""
echo "Pour tester :"
echo "  open \"$DMG_PATH\""
echo ""
echo "Note : macOS va bloquer l'app au premier lancement."
echo "Aller dans Reglages > Confidentialite et securite > Ouvrir quand meme"
echo "Ou en terminal : xattr -cr /Applications/$APP_NAME.app"
