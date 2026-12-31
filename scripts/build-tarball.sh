#!/usr/bin/env bash
# Package the release build as a portable tarball in dist/, for distributions
# without .deb support. It contains the app and an install.sh that installs it
# for the current user, with an app menu entry. The system's libmpv is used.
#
# Pass --no-build to package the existing release build without rebuilding.
set -euo pipefail

APP_ID=io.github.itsfoss.YourFlix
PKG=yourflix

cd "$(dirname "$0")/.."

PUB_VERSION=$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml)
VERSION=${PUB_VERSION%%+*}
ARCH=$(uname -m)
[[ "$ARCH" == x86_64 ]] && ARCH=x64

if [[ "${1:-}" != "--no-build" ]]; then
  scripts/flutter-build.sh
fi

BUNDLE=build/linux/x64/release/bundle
[[ -x "$BUNDLE/$PKG" ]] || { echo "No release build in $BUNDLE. Run without --no-build." >&2; exit 1; }

NAME="solacium-$VERSION-linux-$ARCH"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ROOT="$WORK/$NAME"

mkdir -p "$ROOT/app"
cp -r "$BUNDLE/." "$ROOT/app/"
find "$ROOT/app" -type f \( -name 'lib*_plugin.so' -o -name "$PKG" \) -exec strip --strip-unneeded {} +
install -m 644 "linux/$APP_ID.svg" "$ROOT/$APP_ID.svg"
install -m 644 LICENSE "$ROOT/LICENSE"

cat > "$ROOT/install.sh" <<'EOF'
#!/usr/bin/env bash
# Install YourFlix for the current user:
#   ~/.local/opt/yourflix/          the app
#   ~/.local/bin/yourflix           command to start it
#   ~/.local/share/applications/    app menu entry
# Run it again from a newer download to update. Pass --uninstall to remove.
set -euo pipefail

APP_ID=io.github.itsfoss.YourFlix
PREFIX="$HOME/.local"
OPT="$PREFIX/opt/yourflix"
BIN="$PREFIX/bin/yourflix"
DESKTOP="$PREFIX/share/applications/$APP_ID.desktop"
ICON="$PREFIX/share/icons/hicolor/scalable/apps/$APP_ID.svg"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -rf "$OPT" "$BIN" "$DESKTOP" "$ICON"
  echo "Solacium removed. Your settings and library in ~/.config/yourflix and ~/.local/share/yourflix are kept."
  exit 0
fi

# Read the whole list first: with pipefail, grep -q exiting early would fail the pipe.
libs=$(ldconfig -p 2>/dev/null || /sbin/ldconfig -p 2>/dev/null || true)
if [[ "$libs" != *libmpv.so.2* ]]; then
  echo "Warning: libmpv was not found. Solacium needs it to play videos." >&2
  echo "Install mpv from your distribution's packages; it includes libmpv." >&2
fi

cd "$(dirname "$0")"
rm -rf "$OPT"
mkdir -p "$OPT" "$(dirname "$BIN")" "$(dirname "$DESKTOP")" "$(dirname "$ICON")"
cp -r app/. "$OPT/"
ln -sf "$OPT/yourflix" "$BIN"
cp "$APP_ID.svg" "$ICON"

cat > "$DESKTOP" <<DESKTOP_EOF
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
DESKTOP_EOF

update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
gtk-update-icon-cache -q "$PREFIX/share/icons/hicolor" 2>/dev/null || true

echo "Installed. Start Solacium from your app menu, or run: $OPT/yourflix"
EOF
chmod 755 "$ROOT/install.sh"

find "$ROOT" -type d -exec chmod 755 {} +
find "$ROOT" -type f -exec chmod go-w {} +

mkdir -p dist
OUT="dist/$NAME.tar.xz"
tar -C "$WORK" --owner=0 --group=0 --numeric-owner -cJf "$OUT" "$NAME"
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
