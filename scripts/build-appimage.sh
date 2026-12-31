#!/usr/bin/env bash
# Package the release build as an AppImage in dist/, with mpv included.
#
# The app, mpv and the libraries mpv needs go inside. These come from the system:
#   - glibc, the C++ runtime, graphics drivers and X11/Wayland libraries, which
#     have to match the machine;
#   - GTK 3 and its libraries, so themes, input methods and file dialogs work.
# A few driver-facing libraries (VA-API, VDPAU, Vulkan...) are included only as a
# fallback, used when the system doesn't have its own copy.
#
# Libraries find each other through a relative RUNPATH instead of LD_LIBRARY_PATH,
# so the browser opened for trailers doesn't pick up the bundled ones.
#
# Build on the oldest release you want to support: the AppImage needs a glibc and
# GTK at least as new as the build machine's.
#
#   --no-build      package the existing build without rebuilding
#   --appdir-only   stop after build/appimage/AppDir, without the final file
#
# YOURFLIX_BUNDLE    another app bundle to package, such as a debug build
# APPIMAGE_RUNTIME   the AppImage runtime (default: build/appimage/runtime-x86_64)
set -euo pipefail

APP_ID=io.github.itsfoss.YourFlix
PKG=yourflix
RUNTIME_URL=https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64

cd "$(dirname "$0")/.."

build=1 appdir_only=0
for arg in "$@"; do
  case "$arg" in
    --no-build) build=0 ;;
    --appdir-only) appdir_only=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

[[ "$(uname -m)" == x86_64 ]] || { echo "Only x86_64 is supported for now." >&2; exit 1; }
for tool in patchelf mksquashfs readelf dpkg-query; do
  command -v "$tool" >/dev/null || {
    echo "Missing $tool. Install the tools with: sudo apt install patchelf squashfs-tools binutils" >&2
    exit 1
  }
done

RUNTIME=${APPIMAGE_RUNTIME:-build/appimage/runtime-x86_64}
if (( ! appdir_only )) && [[ ! -s "$RUNTIME" ]]; then
  echo "The AppImage runtime is missing. Download it with:" >&2
  echo "  curl -fL --create-dirs -o $RUNTIME $RUNTIME_URL" >&2
  exit 1
fi

if (( build )); then scripts/flutter-build.sh; fi

BUNDLE=${YOURFLIX_BUNDLE:-build/linux/x64/release/bundle}
[[ -x "$BUNDLE/$PKG" ]] || { echo "No build in $BUNDLE. Run without --no-build." >&2; exit 1; }

VERSION=$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml)
VERSION=${VERSION%%+*}
APPDIR=build/appimage/AppDir
LIB="$APPDIR/app/lib"

rm -rf "$APPDIR"
mkdir -p "$APPDIR/app" "$APPDIR/fallback"
cp -r "$BUNDLE/." "$APPDIR/app/"
find "$APPDIR/app" -type f \( -name 'lib*_plugin.so' -o -name "$PKG" \) -exec strip --strip-unneeded {} +

# ---------------------------------------------------------------- libraries

# Always the system's.
is_system() {
  case "$1" in
    ld-linux*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libresolv.so.*|libutil.so.*|libmvec.so.*) ;;
    libstdc++.so.*|libgcc_s.so.*) ;;
    libGL.so.*|libEGL.so.*|libGLX.so.*|libOpenGL.so.*|libGLdispatch.so.*|libGLESv2.so.*|libdrm.so.*|libgbm.so.*|libepoxy.so.*) ;;
    libX11.so.*|libX11-xcb.so.*|libxcb.so.*|libxcb-render.so.*|libxcb-shm.so.*|libXext.so.*|libXi.so.*|libXrandr.so.*) ;;
    libXrender.so.*|libXfixes.so.*|libXcursor.so.*|libXinerama.so.*|libXcomposite.so.*|libXdamage.so.*) ;;
    libwayland-*.so.*|libxkbcommon.so.*) ;;
    libgtk-3.so.*|libgdk-3.so.*|libgdk_pixbuf-2.0.so.*|libatk-1.0.so.*|libatk-bridge-2.0.so.*|libatspi.so.*) ;;
    libglib-2.0.so.*|libgobject-2.0.so.*|libgio-2.0.so.*|libgmodule-2.0.so.*|libgthread-2.0.so.*) ;;
    libpango*.so.*|libcairo*.so.*|libharfbuzz.so.*|libfribidi.so.*|libfontconfig.so.*|libfreetype.so.*) ;;
    libexpat.so.*|libz.so.*|libdbus-1.so.*|libasound.so.*) ;;
    *) return 1 ;;
  esac
}

# These load drivers or talk to a service on the system, so its own copy is the
# right one. Prints the group a library belongs to.
fallback_group() {
  case "$1" in
    libva.so.*|libva-*.so.*) echo va ;;
    libvdpau.so.*) echo vdpau ;;
    libvulkan.so.*) echo vulkan ;;
    libOpenCL.so.*) echo opencl ;;
    libpipewire-*.so.*) echo pipewire ;;
    libjack.so.*) echo jack ;;
    *) return 1 ;;
  esac
}

needed() { readelf -d "$1" | sed -n 's/.*(NEEDED).*\[\(.*\)\].*/\1/p'; }

mapfile -t queue < <(find "$APPDIR/app" -type f \( -name '*.so' -o -name "$PKG" \))

# Where the system's loader finds each library.
declare -A path_of
while read -r name path; do
  path_of[$name]=$path
done < <(for f in "${queue[@]}"; do ldd "$f" 2>/dev/null || true; done | awk '$2 == "=>" && $3 ~ /^\// {print $1, $3}' | sort -u)

# Follow dependencies, but not those of libraries the system provides.
declare -A seen
sources=()
while (( ${#queue[@]} )); do
  file=${queue[0]}
  queue=("${queue[@]:1}")
  while read -r name; do
    [[ -n "$name" && -z "${seen[$name]:-}" ]] || continue
    seen[$name]=1
    [[ -e "$LIB/$name" ]] && continue
    is_system "$name" && continue
    src=${path_of[$name]:-}
    [[ -n "$src" ]] || { echo "Can't find $name, needed by $file" >&2; exit 1; }
    if group=$(fallback_group "$name"); then
      dest="$APPDIR/fallback/$group/$name"
    else
      dest="$LIB/$name"
    fi
    install -D -m 644 "$src" "$dest"
    sources+=("$src")
    queue+=("$dest")
  done < <(needed "$file")
done

ls "$LIB"/libmpv.so.* >/dev/null 2>&1 || { echo "libmpv was not bundled; is libmpv-dev installed?" >&2; exit 1; }
# media_kit looks for libmpv.so first. Without this link it would find the system's
# copy, if there is one, and the app would run two different mpv libraries at once.
(cd "$LIB" && ln -s libmpv.so.[0-9] libmpv.so)

find "$LIB" -type f -name '*.so*' ! -name libapp.so -exec patchelf --set-rpath '$ORIGIN' {} \;
find "$APPDIR/fallback" -type f -exec patchelf --set-rpath '$ORIGIN:$ORIGIN/../../app/lib' {} \;

# The licence of every bundled library, and the exact package it came from.
mkdir -p "$APPDIR/licenses"
for src in "${sources[@]}"; do
  real=$(readlink -f "$src")
  dpkg -S "$real" 2>/dev/null || dpkg -S "${real#/usr}" 2>/dev/null || echo "No package owns $real" >&2
done | sed 's/: .*//' | sort -u | while read -r pkg; do
  dpkg-query -W -f '${Package} ${Version} (source: ${source:Package} ${source:Version})\n' "$pkg" >> "$APPDIR/licenses/PACKAGES"
  cp -L "/usr/share/doc/${pkg%%:*}/copyright" "$APPDIR/licenses/${pkg%%:*}"
done

# ---------------------------------------------------------------- AppDir

cat > "$APPDIR/AppRun" <<'APPRUN'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")

# Add a bundled driver library only when the system has none.
libs=$(ldconfig -p 2>/dev/null || /sbin/ldconfig -p 2>/dev/null)
for dir in "$here"/fallback/*/; do
  for lib in "$dir"*; do
    [ -e "$lib" ] || continue
    case "$libs" in
      *"$(basename "$lib") "*) ;;
      *) LD_LIBRARY_PATH="${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}${dir%/}"
         export LD_LIBRARY_PATH
         break ;;
    esac
  done
done

exec "$here/app/yourflix" "$@"
APPRUN
chmod 755 "$APPDIR/AppRun"

cat > "$APPDIR/$APP_ID.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Solacium
Comment=Watch your movie and TV library
Exec=$PKG
Icon=$APP_ID
Terminal=false
Categories=AudioVideo;Video;Player;
Keywords=movies;tv;shows;video;player;mpv;
StartupWMClass=$APP_ID
X-AppImage-Version=$VERSION
DESKTOP
install -m 644 "linux/$APP_ID.svg" "$APPDIR/$APP_ID.svg"
ln -s "$APP_ID.svg" "$APPDIR/.DirIcon"
install -m 644 LICENSE "$APPDIR/LICENSE"

find "$APPDIR" -type d -exec chmod 755 {} +
find "$APPDIR" -type f -exec chmod go-w {} +

echo "Bundled $(find "$LIB" "$APPDIR/fallback" -type f | wc -l) libraries; $APPDIR is $(du -sh "$APPDIR" | cut -f1)"
if (( appdir_only )); then exit 0; fi

# ---------------------------------------------------------------- AppImage

# An AppImage is the runtime followed by a squashfs image of the AppDir.
mkdir -p dist
OUT="dist/Solacium-$VERSION-x86_64.AppImage"
SQUASHFS=build/appimage/app.squashfs
rm -f "$SQUASHFS"
mksquashfs "$APPDIR" "$SQUASHFS" -root-owned -noappend -no-progress -quiet -comp zstd -Xcompression-level 19 -b 1M
cat "$RUNTIME" "$SQUASHFS" > "$OUT"
rm -f "$SQUASHFS"
chmod 755 "$OUT"

echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
