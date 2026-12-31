#!/usr/bin/env bash
# Build a release and install it for the current user:
#   ~/.local/opt/yourflix/          the app bundle
#   ~/.local/bin/yourflix           command to start it
#   ~/.local/share/applications/    launcher entry, so it shows up in the app menu
# Run it again after pulling changes to update. Pass --uninstall to remove.
set -euo pipefail

APP_ID=io.github.itsfoss.YourFlix
PREFIX="$HOME/.local"
OPT="$PREFIX/opt/yourflix"
BIN="$PREFIX/bin/yourflix"
DESKTOP="$PREFIX/share/applications/$APP_ID.desktop"
ICON="$PREFIX/share/icons/hicolor/scalable/apps/$APP_ID.svg"
# Launcher and icon from before the app ID changed, removed so the menu has one entry.
OLD_APP_ID=io.github.abhishekpc.YourFlix
OLD_FILES=("$PREFIX/share/applications/$OLD_APP_ID.desktop" "$PREFIX/share/icons/hicolor/scalable/apps/$OLD_APP_ID.svg")

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$OPT" "$BIN" "$DESKTOP" "$ICON" "${OLD_FILES[@]}"
  echo "Solacium removed. Your settings and library in ~/.config/yourflix and ~/.local/share/yourflix are kept."
  exit 0
fi

cd "$(dirname "$0")/.."
scripts/flutter-build.sh

rm -rf "$OPT"
mkdir -p "$OPT" "$(dirname "$BIN")" "$(dirname "$DESKTOP")" "$(dirname "$ICON")"
cp -r build/linux/x64/release/bundle/. "$OPT/"
ln -sf "$OPT/yourflix" "$BIN"
rm -f "${OLD_FILES[@]}"
cp linux/$APP_ID.svg "$ICON"

cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=Solacium
Comment=Watch your movie and TV library
Exec=$OPT/yourflix
Icon=$APP_ID
Terminal=false
Categories=AudioVideo;Video;Player;
Keywords=movies;tv;shows;video;player;mpv;
StartupWMClass=$APP_ID
EOF

update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
gtk-update-icon-cache -q "$PREFIX/share/icons/hicolor" 2>/dev/null || true

echo "Installed. Start it from your app menu, or run: $OPT/yourflix"
