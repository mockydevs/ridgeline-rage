#!/usr/bin/env bash
# Packs the exported Linux game as an installer for Ubuntu, Debian and Mint.
# Use: linux_deb.sh <folder with the exported game> <version> <file to write>
set -euo pipefail
game="$1"
version="$2"
out="$3"
here="$(cd "$(dirname "$0")" && pwd)"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
chmod 755 "$root"
mkdir -p "$root/DEBIAN" "$root/opt/ridgeline-rage" "$root/usr/bin" \
	"$root/usr/share/applications" "$root/usr/share/icons/hicolor/scalable/apps"
cp -r "$game/." "$root/opt/ridgeline-rage/"
chmod 755 "$root/opt/ridgeline-rage/RidgelineRage.x86_64"
ln -s /opt/ridgeline-rage/RidgelineRage.x86_64 "$root/usr/bin/ridgeline-rage"
cp "$here/../assets/icon.svg" "$root/usr/share/icons/hicolor/scalable/apps/ridgeline-rage.svg"
cat > "$root/usr/share/applications/ridgeline-rage.desktop" <<'END'
[Desktop Entry]
Type=Application
Name=Ridgeline Rage
Comment=An open-world adventure in Kenya
Exec=ridgeline-rage
Icon=ridgeline-rage
Categories=Game;
Terminal=false
END
cat > "$root/DEBIAN/control" <<END
Package: ridgeline-rage
Version: $version
Architecture: amd64
Section: games
Priority: optional
Maintainer: The Ridgeline Rage project <mockydevs@users.noreply.github.com>
Homepage: https://github.com/mockydevs/ridgeline-rage
Installed-Size: $(du -sk "$root/opt" | cut -f1)
Depends: libc6
Recommends: libvulkan1, mesa-vulkan-drivers
Description: An open-world adventure in Kenya
 Ride, drive and explore real places. Free and open source; an early prototype.
END
# The game's own files are already packed tightly: little more is to be gained.
dpkg-deb --root-owner-group -Zgzip -z1 --build "$root" "$out"
