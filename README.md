# AnodE

A proxy client for **Android, iOS, macOS, Windows, Linux, OpenWrt routers and LG TVs (webOS)**, laid out like Shadowrocket. It runs the Hiddify engine, so it speaks every protocol that engine has. Each subscription shows its usage, as Karing does.

AnodE is a fork of [Hiddify](https://github.com/hiddify/hiddify-app) and keeps Hiddify's engine, platform code and features. The interface is new.

## Download

Get the [latest release](https://github.com/rahaanet2025/anode/releases/latest).

| Platform | File | Notes |
|---|---|---|
| Android 7+ (phones, tablets, Android TV) | `AnodE-Android-arm64.apk` (most phones), `-arm7`, `-x86_64`, `-universal` | |
| Windows 10/11 | `AnodE-Windows-Setup-x64.exe`, or `AnodE-Windows-Portable-x64.zip` | Not code-signed. If SmartScreen warns, choose "More info", then "Run anyway". |
| macOS 12+ | `AnodE-MacOS.dmg` | Ad hoc signed. The first time, right-click the app and choose Open. |
| Linux x64 / arm64 | `.AppImage`, `.deb`, `.rpm` | |
| iOS / iPadOS | `AnodE-iOS-unsigned.ipa` | You have to sign it yourself, with TrollStore, AltStore/SideStore, Sideloadly, ESign or a signing service. VPN apps need a paid Apple developer account; a free account can't sign the network extension. |
| OpenWrt 21.02+ (any CPU) | `anode-openwrt-install.sh` | Installs the engine and a LuCI page. See below. |
| LG TV (webOS 4+) | `AnodE-webOS-TV.ipk` | AnodE TV: the remote of AnodE on your router. See below. |

### OpenWrt

```sh
sh -c "$(wget -qO- https://github.com/rahaanet2025/anode/releases/latest/download/anode-openwrt-install.sh)"
```

Then open **LuCI → Services → AnodE**, paste your subscription link and connect. In Router mode the whole network behind the router goes through the server. In Proxy mode only the proxy port on 12334 does. The router picks the fastest server of the subscription by itself.

### LG TVs (webOS)

webOS gives apps no VPN, so no app can tunnel an LG TV by itself. AnodE runs on the router instead: in Router mode the whole home goes through the server, the TV too.

**AnodE TV** is the remote for that, in the same layout as the app:
- connect and disconnect
- Router or Proxy mode
- restart the engine
- the subscription's upload, download, total and expiry

It reaches the router through the router's own web API, with the LuCI user and password.

To install it, use the [Developer Mode](https://webostv.developer.lge.com/develop/getting-started/developer-mode-app) app and `ares-install AnodE-webOS-TV.ipk`, or Homebrew Channel on a rooted TV. AnodE TV has no proxy code in it, so it can be sent to the LG Content Store through LG Seller Lounge, which needs a seller account.

Android TV and Google TV run the Android APK.

## Protocols

The engine is hiddify-core. Its sing-box fork carries the protocols below, and AnodE uses all of them:

VLESS (Reality, XTLS Vision, WS, gRPC, HTTPUpgrade, XHTTP), VMess, Trojan, Shadowsocks (2022 included), ShadowTLS, Hysteria, Hysteria2, TUIC, Juicity, ShadowQUIC, NaïveProxy, AnyTLS, **Mieru** (TCP/UDP, traffic patterns), **Sudoku**, **TrustTunnel** (HTTP/2 and HTTP/3), Snell, SSH, WireGuard, AmneziaWG, WARP, MASQUE, Tor, Psiphon, OpenVPN, OpenConnect, HTTP and SOCKS.

These import from subscriptions (base64, sing-box JSON, Clash/Clash.Meta YAML, Xray JSON) or from single links (`vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://`, `tuic://`, `mieru://`, `tt://`, `wg://`, ...).

## What is different from Hiddify

- **Four tabs on every layout: Home, Config, Data and Settings.**
  - **Home** has the connect switch, the Global Routing mode (Rule or Proxy) and the Connectivity Test.
  - Below them, every subscription folds open to its servers. Each server shows its flag, protocol and transport, and its ping.
  - A server can be picked while disconnected, or in a profile that is not in use. The engine takes it on connect.
- **Subscription usage.** Under each subscription's name: upload, download, total and expiry, with a bar. The Data tab shows the same for the profile in use.
- **Pings without connecting.** While disconnected, the Connectivity Test times a TCP connection to every server. While connected, it uses the engine's own test through the tunnel.
- **Data tab.** Run time, connections, total traffic, speed and engine memory, plus the logs, connection health, leak test and the proxy list.
- **OpenWrt.** A LuCI page for hiddify-core: subscription, usage, Router or Proxy mode, and log.
- **AnodE TV.** A webOS app for LG TVs that controls AnodE on the router.
- **Name, icon and app ID.** New ones (`app.anode.client` on Android), so AnodE installs next to Hiddify. The icon is drawn from one picture, `tool/anode/icon.webp.b64`.
- **Nothing sent to Hiddify's servers.**
  - No Telegram channel prompt.
  - Crash reports can be saved or shared, not uploaded.
  - Update checks come from this repository's releases.

Everything else is Hiddify's: the settings, routing rules, DNS, TLS tricks, chains (WARP and Psiphon hops), kill switch, per-app routing, deep links, the tray icon and the home-screen widgets.

## Building

The workflow `.github/workflows/anode.yml` builds every platform on each push to `dev` or `main`, and publishes a release for each `v*` tag. Before it builds, `tool/anode/apply.sh`:

- draws the icons (`icons.py`);
- renames the app in the translations (`rename.py`);
- applies the changes to upstream files (`patches.py`, from `patches.json`).

The upstream files stay as they are in git, so merges from Hiddify stay simple; a patch that no longer matches stops the build.

To keep one Android signing key across releases, add four repository secrets: `ANDROID_SIGNING_KEY` (the base64 of a .jks), `ANDROID_SIGNING_STORE_PASSWORD`, `ANDROID_SIGNING_KEY_PASSWORD` and `ANDROID_SIGNING_KEY_ALIAS`. Without them each build is signed with a throwaway debug key, and an update then needs an uninstall first.

The new interface is in `lib/features/rocket/`. The OpenWrt page is in `openwrt/`, and AnodE TV is in `webos/`.

## License and credit

AnodE is built on [Hiddify](https://github.com/hiddify/hiddify-app) and [hiddify-core](https://github.com/hiddify/hiddify-core), by the Hiddify team, and on [sing-box](https://github.com/SagerNet/sing-box). It is licensed the same way: GPL-3.0 with the Hiddify terms. See [LICENSE.md](LICENSE.md), which is unchanged from the original.

- Non-commercial: no sales and no ads.
- Source on GitHub as a fork of hiddify-app.
- Releases made by GitHub Actions.

The changes AnodE made are listed above.
