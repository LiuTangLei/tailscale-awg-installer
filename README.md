# Tailscale + AmneziaWG / QUIC

[中文](doc/README-zh.md) · [فارسی](doc/README-fa.md) · [Русский](doc/README-ru.md) · [Releases](https://github.com/LiuTangLei/tailscale/releases/latest)

**Current desktop/server release: [v1.106.7](https://github.com/LiuTangLei/tailscale/releases/tag/v1.106.7).** Router and mobile clients are released separately in the repositories below.
A Tailscale fork with AmneziaWG and obfuscated QUIC transports. It works with the official Tailscale control plane and Headscale, and behaves like standard Tailscale until you choose another transport.

[![Release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=release)](https://github.com/LiuTangLei/tailscale/releases/latest) [![Docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=docker)](https://hub.docker.com/r/ltlei/tailscale-awg/tags)

Release tags match upstream Tailscale versions (`vX.Y.Z`).
This repository provides installation entry points and documentation. Core binaries are released by the [Tailscale fork](https://github.com/LiuTangLei/tailscale/releases), and router packages by the [router adaptation repository](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases).

## Features

- **Three node-wide transports**: standard WireGuard (default), AWG v3 / v2, and QUIC.
- **AWG v3**: header protection, payload padding and randomized timing. AWG v2 remains available for older peers.
- **QUIC**: HTTP/3 over TLS with tuned BBRv3. Peers trust each other by node key automatically, so there are no parameters to sync.
- **0-RTT reconnects** between v1.104.2+ nodes, with single-use tickets and a full-handshake fallback. QUIC peers on v1.104.1 stay compatible.
- **Better under reordering**: reordered QUIC packets are no longer dropped as duplicates.
- **Optional server role**: `tailscale awg server on` makes clients use a Chromium-style TLS ClientHello when they connect to this node.
- **One-command switching** with automatic restart, plus `tailscale awg doctor` for diagnostics.
- **Safe upgrades**: installers check SHA-256 digests, roll back on failure and keep the active transport.

## Install

Linux and macOS require `jq`. The installer contacts `api.github.com` directly even with an explicit tag. It stops if either SHA-256 digest is missing or the release tag does not match.

| Platform | Install / download | Version |
| --- | --- | --- |
| Linux | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| macOS | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-macos.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Windows (Admin PowerShell) | `iwr -useb https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1 \| iex` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Docker | `ltlei/tailscale-awg:latest` ([see below](#docker)) | [![docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=)](https://hub.docker.com/r/ltlei/tailscale-awg/tags) |
| OpenWrt | [Installer, packages and feed](https://github.com/LiuTangLei/openwrt-tailscale-awg) | [![openwrt](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| ASUS stock / Merlin | [One-command installer](#asus-stock--merlin) | [![asus](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| MikroTik RouterOS (ARMv7) | [One-line USB setup in WebFig or WinBox](https://github.com/LiuTangLei/openwrt-tailscale-awg/blob/mikrotik-v1.106.7/mikrotik/README.md) | [v1.106.7 router package](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/tag/mikrotik-v1.106.7) |
| Android | [Signed APK](https://github.com/LiuTangLei/tailscale-android/releases/latest) | [![android](https://img.shields.io/github/v/release/LiuTangLei/tailscale-android?label=)](https://github.com/LiuTangLei/tailscale-android/releases/latest) |
| iOS | [AwgScale IPA](https://github.com/LiuTangLei/AwgScale/releases/latest) | [![ios](https://img.shields.io/github/v/release/LiuTangLei/AwgScale?label=)](https://github.com/LiuTangLei/AwgScale/releases/latest) |

- Prefer to install by hand? See the [manual installation guide](doc/manual-install.md) for Linux, macOS, Windows, OpenWrt and mobile.
- Desktop installers install the latest release on x86_64 / ARM64; the Linux installer also supports 32-bit ARMv7 when the release publishes `linux-armv7` assets. Add `--version <tag>` (Windows: `-Version <tag>`) to pin a release, for example `v1.106.7`. On Linux / macOS, `--uninstall` removes it.
- macOS uses the CLI/utun daemon; moving from Tailscale.app requires signing in again.
- Windows v1.106.7 uses the official 1.106.6 GUI. The installer upgrades the CLI and service to 1.106.7.
- iOS needs TrollStore or a Packet Tunnel entitlement; the IPA is not App Store signed.
- A system package update may restore official binaries. Rerun the installer if `tailscale awg` disappears.

### ASUS stock / Merlin

Run as root over SSH:

```sh
# Direct from GitHub
curl -fsSL https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest/download/install-asus.sh -o /tmp/install-asus.sh && /bin/sh /tmp/install-asus.sh

# ASUS
curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install.sh -o /tmp/install.sh && /bin/sh /tmp/install.sh --mirror https://gh-proxy.org
```

The installer checks the CPU, kernel, startup hook and free space before downloading the compressed payload, tries download mirrors automatically, and opens the [ASUS management menu](https://github.com/LiuTangLei/openwrt-tailscale-awg/blob/main/asus/README.md). After installation, reopen the menu offline anytime with `/jffs/addons/tailscale-awg/tailscale-asus menu` for login, AWG/QUIC, status, logs, updates and rollback. Always use `/bin/sh`: ASUS stock firmware may ship a vendor utility named `/usr/sbin/sh` ahead of `/bin/sh` in `PATH`. Bash and USB storage are not required.

ARM64 / ARMv7 with Linux 3.2 or newer are supported; ET12 stock and ET8 Merlin have been tested. Compressed files stay in JFFS and the program runs from RAM. Merlin enables JFFS custom scripts when needed; stock firmware needs an existing fwtool custom-init or Entware startup hook. The installer does not modify firmware partitions. Pass `--no-menu` for unattended installation (for example `/bin/sh /tmp/install-asus.sh --no-menu`). `--mirror https://<your-mirror>` prefers a custom mirror for the checksum-pinned manager, manifest and payload; it is never trusted to supply a script that runs as root. The update menu uses GitHub directly. If it is unreachable, transfer the official script from a trusted computer.

## GitHub mirrors

Download the installer directly from GitHub. Use `--mirror` on Linux/macOS or `-MirrorPrefix` on Windows to accelerate verified downloads.

```bash
# macOS: replace install-linux.sh with install-macos.sh
curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \
  | bash -s -- --mirror https://ghfast.top
```

```powershell
$m = 'https://ghfast.top'
$code = (iwr -useb "https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1").Content
& ([scriptblock]::Create($code)) -MirrorPrefix $m
```

| Mirror | Notes |
| --- | --- |
| `https://ghfast.top` | Default in the OpenWrt installer |
| `https://gh-proxy.org` | Used by the OpenWrt installer |
| Your own | Any proxy that serves `https://<mirror>/https://github.com/...`, for example a self-hosted [gh-proxy](https://github.com/hunshcn/gh-proxy) on Cloudflare Workers or Docker |

- Public mirrors are third-party services that can change or go offline. Use your own for important machines.
- OpenWrt and ASUS try download mirrors automatically. OpenWrt uses `install.sh --custom-proxy` for your own mirror; ASUS accepts `--mirror https://<mirror>` (or `TS_ASUS_MIRROR`) for checksum-pinned downloads only.

## Connect and configure

```bash
tailscale up
```

For Headscale: `tailscale up --login-server https://your-headscale-domain`.

| Action | Command |
| --- | --- |
| Choose AWG v3 (default), v2 or QUIC | `tailscale awg set` |
| Enable QUIC | `tailscale awg set --yes quic` |
| Show / save AWG JSON | `tailscale awg get` |
| Apply saved JSON | `tailscale awg set '<JSON>'` |
| Copy a compatible online peer's profile | `tailscale awg sync` |
| Declare this node a QUIC server | `tailscale awg server on` |
| Return to standard WireGuard | `tailscale awg reset` |
| Check active mode / diagnose | `tailscale awg status` / `tailscale awg doctor` |

- AWG peers need matching shared fields. Generate a profile once, save the JSON, then distribute or sync it.
- QUIC applies to the whole node and every communicating node must enable it. There is no automatic fallback to WireGuard. Enabling QUIC clears the AWG profile, so save the JSON first if you need it later.
- Transport changes restart the local service and briefly interrupt VPN traffic. Keep another way to reach remote machines.

## Docker

Use [docker-compose.yml](docker-compose.yml) with `ltlei/tailscale-awg:latest` or `:v1.106` on amd64, arm64, arm/v7 or 386. These registry tags may lag behind GitHub releases.

```bash
curl -fsSLO https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/docker-compose.yml
docker compose pull
docker compose up -d
docker compose exec tailscaled tailscale up
```

**GitHub Container Registry (GHCR) mirror.** If Docker Hub is rate-limiting your pulls, use the public mirror `ghcr.io/liutanglei/tailscale-awg:v1.106.7`, `:v1.106`, or `:latest`. It contains the same multi-platform image as Docker Hub (amd64, arm64, arm/v7, and 386); no GitHub login is needed to pull. For example:

```bash
docker pull ghcr.io/liutanglei/tailscale-awg:v1.106.7
```

To use it with either Compose example, replace only the `tailscaled` service's `image:` value with `ghcr.io/liutanglei/tailscale-awg:latest` (or pin `:v1.106.7`), then run the normal pull/up commands. The default image remains Docker Hub. [Package page](https://github.com/LiuTangLei/tailscale/pkgs/container/tailscale-awg).

**Offline import of v1.106.7.** Download the multi-platform OCI archive [tailscale-awg_1.106.7_oci.tar](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.7/tailscale-awg_1.106.7_oci.tar) and [SHA256SUMS](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.7/SHA256SUMS) from GitHub. Copy both to the same directory on a Linux host with Docker’s containerd image store. Run the following commands there.

```bash
archive=tailscale-awg_1.106.7_oci.tar
grep -F "  $archive" SHA256SUMS | sha256sum -c - &&
  docker image load -i "$archive" &&
  docker image tag sha256:86ca277f071ae07aaee7e19c0d85cd5c4eb6395b24ec5ebdccea9997335fb569 ltlei/tailscale-awg:local-v1.106.7
```

For offline Compose, set the `tailscaled` image to `ltlei/tailscale-awg:local-v1.106.7` in your Compose file. Skip `docker compose pull` and start with `docker compose up -d --pull never`.

For Headscale, append `--login-server https://your-headscale-domain`. For unattended login, provide `TS_AUTHKEY` privately and never commit it.

Inside a container, stage transport changes and then restart the container:

```bash
docker compose exec tailscaled tailscale awg set --no-restart --yes quic
docker compose restart tailscaled
```

For AWG, replace `--yes quic` with `'<JSON>'`.

- Keep the image's `containerboot` command and the **whole** `./tailscale-state` directory. Never share live node state between daemons.
- TUN mode needs `/dev/net/tun` and `NET_ADMIN`; routes apply inside the container. Exit nodes and subnet routers also need forwarding and approval in the control plane. With `TS_AUTH_ONCE=true`, later routing changes need an explicit `tailscale set`.
- Without TUN or extra capabilities, use [compose.userspace.yml](compose.userspace.yml) **on its own** (`docker compose -f compose.userspace.yml up -d`, and the same `-f` for later commands). Applications must use its SOCKS5 proxy on `1055` or HTTP proxy on `1056`.

## Troubleshooting

Check `tailscale version`, `tailscale netcheck`, `tailscale awg doctor` and `tailscale ping --tsmp <peer>`. A plain `tailscale ping` alone does not prove application traffic works. When reporting an [issue](https://github.com/LiuTangLei/tailscale-awg-installer/issues), include both peers' versions and diagnostics.

[BSD 3-Clause License](LICENSE) · [Tailscale](https://github.com/tailscale/tailscale) · [AmneziaWG](https://github.com/amnezia-vpn/amneziawg-go)
