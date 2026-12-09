#!/usr/bin/env bash
# Packs the LuCI page of Parvaz for OpenWrt, for every architecture (it is scripts only):
#   luci-app-parvaz_<version>_all.ipk   opkg, OpenWrt 24.10 and earlier
#   luci-app-parvaz-<version>.tar.gz    the same files, for apk (OpenWrt 25.12) and by hand
# and the installer, which also installs hiddify-core, the engine.
#   bash openwrt/build.sh <out dir>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "${1:-out}" && cd "${1:-out}" && pwd)"
version="${PARVAZ_VERSION:-$(git -C "$here" describe --tags --match 'v[0-9]*' --abbrev=0 2>/dev/null || echo v1.0.0)}"
version="${version#v}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/data" "$work/control"
cp -R "$here/files/." "$work/data/"
chmod 0755 "$work/data/usr/libexec/parvaz-ctl"

cat > "$work/control/control" <<CONTROL
Package: luci-app-parvaz
Version: ${version}-1
Depends: luci-base, rpcd
Architecture: all
Section: luci
Maintainer: Parvaz
Description: Parvaz for the router: one LuCI page for hiddify-core (subscription, usage, mode, log)
CONTROL
cat > "$work/control/postinst" <<'POST'
#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
chmod 0755 /usr/libexec/parvaz-ctl
rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
/etc/init.d/rpcd reload 2>/dev/null
exit 0
POST
chmod 0755 "$work/control/postinst"

tar_opts=(--owner=0 --group=0 --numeric-owner --sort=name --mtime='2026-01-01 00:00:00')
# files only, no directory entries: unpacked over /, an entry for ./ or ./usr would change the
# owner and mode of the router's own directories
( cd "$work/data" && find . -type f | sort > "$work/files" && tar "${tar_opts[@]}" -czf "$work/data.tar.gz" -T "$work/files" )
( cd "$work/control" && tar "${tar_opts[@]}" -czf "$work/control.tar.gz" . )
echo "2.0" > "$work/debian-binary"
( cd "$work" && tar "${tar_opts[@]}" -czf "$out/luci-app-parvaz_${version}-1_all.ipk" ./debian-binary ./control.tar.gz ./data.tar.gz )
( cd "$work/data" && tar "${tar_opts[@]}" -czf "$out/luci-app-parvaz-${version}.tar.gz" -T "$work/files" )
cp "$here/install.sh" "$out/parvaz-openwrt-install.sh"
ls -la "$out"
