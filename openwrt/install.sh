#!/bin/sh
# Parvaz for OpenWrt: installs hiddify-core (the engine, with every protocol of the app) from its
# own release, then the Parvaz page of LuCI (Services > Parvaz) from Parvaz's latest release.
#   sh -c "$(wget -qO- https://github.com/rahaanet2025/hiddify-app/releases/latest/download/parvaz-openwrt-install.sh)"
# Run it again to update both.
set -e

REPO="rahaanet2025/hiddify-app"
CORE_INSTALLER="https://raw.githubusercontent.com/hiddify/hiddify-core/main/installer.sh"

say() { printf '\033[1;34m%s\033[0m\n' "$*"; }

fetch() {
	# fetch <url> <file>
	if command -v curl >/dev/null 2>&1; then curl -fsSL -o "$2" "$1"; else wget -qO "$2" "$1"; fi
}

[ "$(id -u)" = "0" ] || { echo "run as root" >&2; exit 1; }
[ -f /etc/openwrt_release ] || echo "warning: this does not look like OpenWrt" >&2

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

say "1/3 hiddify-core, the engine"
if [ -x /usr/bin/hiddify-core ] && [ "$1" != "--update-core" ]; then
	echo "already installed: $(/usr/bin/hiddify-core version 2>/dev/null | head -n 1) (--update-core to update it)"
else
	fetch "$CORE_INSTALLER" "$tmp/core-installer.sh"
	sh "$tmp/core-installer.sh"
fi

say "2/3 the Parvaz page"
fetch "https://api.github.com/repos/$REPO/releases/latest" "$tmp/release.json"
url="$(grep -o '"browser_download_url": *"[^"]*luci-app-parvaz-[0-9][^"]*\.tar\.gz"' "$tmp/release.json" | head -n 1 | sed 's/.*"\(https[^"]*\)"/\1/')"
[ -n "$url" ] || { echo "no luci-app-parvaz in the latest release of $REPO" >&2; exit 1; }
fetch "$url" "$tmp/luci-app-parvaz.tar.gz"
tar -xzf "$tmp/luci-app-parvaz.tar.gz" -C /
chmod 0755 /usr/libexec/parvaz-ctl

say "3/3 LuCI"
rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
/etc/init.d/rpcd reload 2>/dev/null || true

say "Done: open LuCI > Services > Parvaz, paste your subscription link and connect."
