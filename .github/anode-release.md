AnodE is a multi-platform proxy client with a Shadowrocket-style layout. It runs the Hiddify engine and shows each subscription's usage like Karing.

| Platform | File |
|---|---|
| Android | `AnodE-Android-arm64.apk` (most phones), `-arm7`, `-x86_64`, `-universal` |
| Windows | `AnodE-Windows-Setup-x64.exe`, `AnodE-Windows-Portable-x64.zip` |
| macOS | `AnodE-MacOS.dmg` (the first time, right-click the app and choose Open) |
| Linux | `AnodE-Linux-x64.AppImage`, `.deb`, `.rpm`, and the same for arm64 |
| iOS | `AnodE-iOS-unsigned.ipa` (sign it with TrollStore, AltStore/SideStore, Sideloadly or a signing service; the VPN needs a paid developer account) |
| LG TV (webOS) | `AnodE-webOS-TV.ipk` (AnodE TV: the remote of AnodE on the router; install it with Developer Mode) |
| OpenWrt | `anode-openwrt-install.sh`; or `luci-app-anode_*_all.ipk` together with hiddify-core |

OpenWrt, one line:

```sh
sh -c "$(wget -qO- https://github.com/rahaanet2025/anode/releases/latest/download/anode-openwrt-install.sh)"
```

The supported protocols are VLESS (Reality, Vision, WS, gRPC, XHTTP), VMess, Trojan, Shadowsocks, ShadowTLS, Hysteria, Hysteria2, TUIC, Juicity, ShadowQUIC, Naïve, AnyTLS, Mieru, Sudoku, TrustTunnel, Snell, SSH, WireGuard, AmneziaWG, WARP, MASQUE, Tor, Psiphon, OpenVPN, OpenConnect, HTTP and SOCKS.

`SHA256SUMS` lists every file. AnodE is built on Hiddify (GPL-3.0 with the Hiddify terms); the README lists what changed.
