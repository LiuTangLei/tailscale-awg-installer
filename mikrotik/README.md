# Tailscale AWG on MikroTik RouterOS

Run an AWG client on the router and use an existing Tailscale exit node.
The wizard can also advertise your LAN and give selected Tailscale devices
access to WebFig. Each LAN and management option is opt-in. This experimental build
targets **32-bit ARMv7** and pins **Tailscale AWG v1.106.4** at
[`0c9ba95148691c940c355a3c388daf5de9460432`](https://github.com/LiuTangLei/tailscale/tree/0c9ba95148691c940c355a3c388daf5de9460432).
The contributor tested the earlier v1.104.7 build on **hAP ac²**, RouterOS
**7.23.8**, with the matching `container` package. This v1.106.4 package has
local build and isolated container checks; physical RouterOS validation has
not yet been repeated for this version.

## Install with one line

Start from a local **WebFig → Terminal** or **WinBox → New Terminal** session.
Keep a local way back in. Use a mounted **ext4 USB drive** with 64 MiB free, at
least 38 MiB free RAM, working DNS, correct time and HTTPS access to GitHub.
[Enable containers](https://manual.mikrotik.com/docs/containers/) first.
RouterOS may require physical confirmation and a reboot. The installer
never formats disks, enables device mode or reboots the router.

Copy the whole line. It pins the SHA-512 of the installer from the
[experimental release](https://github.com/LiuTangLei/tailscale-awg-installer/releases/tag/mikrotik-v1.106.4-1)
in this repository. The wizard verifies both payloads before setup.
You can also [build locally](MANUAL.md#local-build).

```routeros
{ :if ([:len [/system/package/find where name="container" and disabled=no]]=0) do={:error "Install the matching container package first"}; :local s ([/tool/fetch url="https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/refs/tags/mikrotik-v1.106.4-1-files/install.rsc" check-certificate=yes output=user as-value]->"data"); :if ([:convert $s transform=sha512 to=hex]!="90dfdd60404b8e7024ec94e979b05e2c1edc616b987e90c0c98bac2e6b1ac35acd07123b797dbebf76350d35580b6eb94346c3fa7da59761927a6c181553c333") do={:error "Installer checksum mismatch"}; [:parse $s] }
```

1. Check the detected USB slot, bridge, subnet and WAN members. Enter the
   **Tailscale IPv4** of an online AWG exit node that supports profile sync.
2. Answer `y` to route LAN internet through it. Answer the next question
   separately to let approved tailnet devices reach the LAN. Enter individual
   admin IPs for WebFig, separated by commas, or press Enter to leave it off.
3. Review the summary, type `INSTALL` and open the private sign-in link.
   Keep the terminal open. If the exit has its own allowlist, authorize the
   new node there. Setup checks the peer, tunnel routes and DNS before changing
   LAN routing. Login and exit failures can be retried with the same line and
   `RESUME`. The wizard also rolls back its optional rules after a
   final setup error and preserves the node identity for `RESUME`.
4. If you chose to advertise the LAN, approve the subnet in Tailscale Machines
   and restrict access with tailnet policy. Clients must accept subnet routes.
   Check the public IP from a LAN client and compare it with the exit node.

## What changes

- A fresh installation uses `<USB>/tsawg`, `tsawg-usb`, `tsawg-veth` and
  `172.18.24.0/30`. The client has a 32 MiB memory limit. Protect the USB
  drive and its **unencrypted node identity**. Keep an encrypted backup.
- The example supports a single private IPv4 /24 on a bridge and existing
  masquerade through the `WAN` list. Check for other VPN rules first. The
  installer leaves WAN priorities and existing containers alone. For custom
  routing, a single-boot RAM trial or an existing node, see the
  [manual guide](MANUAL.md) and [USB migration](USB.md).
- LAN routing covers public **IPv4**. Private destinations stay local.
  Client TCP/UDP DNS to the bridge address goes to 1.1.1.1 through the exit.
  The router keeps its own DNS and time sync. Check IPv6 independently.
  Review [FastTrack exclusions](https://help.mikrotik.com/docs/spaces/ROS/pages/328227/Packet%2BFlow%2Bin%2BRouterOS)
  when adding other forwarding rules.
- **With USB mounted, a tunnel outage blocks routed public IPv4. With USB
  absent, LAN and DNS fall back to ordinary WAN.** The watcher runs every
  10 seconds after a 30-second startup grace period for missing disks. Keep
  the drive on the same hub port. Only insert trusted media.
- Optional WebFig uses `http://<node-tailscale-ip>:8080/`. Both the container
  and RouterOS check individual Tailscale source addresses. No WAN listener
  is added. Tailscale encrypts traffic to the container. The final local hop
  reaches the existing HTTP service, including REST if enabled. A RouterOS
  login is still required. [Revoke access](MANUAL.md#optional-webfig-over-tailscale).

## Reboot and LTE failover

The contributor's v1.104.7 hAP ac² tests restored the identity, subnet route
and exit traffic after reboot. With a USB hub and LTE modem, a live TCP
session continued through the exit when Ethernet was unplugged. These
hardware results have not been rerun with v1.106.4. Reconnection times vary.

RouterOS must already have a working primary and backup route, for example
DHCP distances 1 and 2. A hub can change `lte1` to `lte2`. Check the actual
interface and WAN membership before testing. The wizard uses the WAN list
for container egress and leaves modem provisioning to RouterOS.

```routeros
/ip/route/print where dst-address=0.0.0.0/0 and routing-table=main
/interface/list/member/print where list=WAN
/container/print where name="tsawg-usb"
/system/scheduler/print where name="tsusb-watch"
/ip/firewall/filter/print stats where comment~"^TSRAM LAN "
```

If a verified modem is missing from the WAN list, review any firewall rules
that use this list first. Add just the actual uplink, for example
`/interface/list/member/add list=WAN interface=lte2`. Keep WAN input protected.
Test with a real client. Check its connection and rising byte counts in both
directions on the exit before and after disconnecting the primary link.
A peer ping alone cannot verify exit forwarding.

## Diagnostics and rollback

Rerunning the line on a completed installation prints status without
reinstalling or upgrading the client. Use `/ctl peers` and `/ctl check` in the container shell. Check
free RAM, available USB space and the exit firewall if setup stops. Never
share login URLs, node state, keys or profile JSON.

If a remote client can reach WebFig but cannot open a LAN device, verify
the selected subnet route, overlapping local networks, ACLs and other VPN
filters on that client. On Windows compare the route, an ICMP probe through
Tailscale and an HTTP request. Replace the example with your device's IP.

```powershell
Find-NetRoute -RemoteIPAddress 192.168.88.10
tailscale ping --icmp 192.168.88.10
curl.exe --noproxy "*" --max-time 5 http://192.168.88.10/ -o NUL -w "%{http_code}"
```

To restore direct LAN access immediately from a local RouterOS terminal,
disable the watcher first, then disable the dedicated LAN entry.

```routeros
/system/scheduler/disable [find where name="tsusb-watch" and comment="Tailscale USB routing"]
/ip/firewall/address-list/disable [find where list="TSRAM-live" and comment="TSUSB LAN enabled"]
```

To remove the LAN policy, review and upload [lan-rollback.rsc](lan-rollback.rsc)
and import it once. This keeps the client, WebFig and subnet advertisement.
Withdraw the advertised route in Tailscale separately. If setup found
conflicting records, inspect them before retrying. Never delete a live
state directory to clear an installer error.

## Version updates

The command above pins **v1.106.4** and the wizard in
`mikrotik-v1.106.4-1-files`. Older community commands remain pinned to their
original v1.104.7 payloads and do not receive these source fixes automatically.
Every updated wizard needs a new distribution tag and matching checksums.

There is currently no automatic in-place upgrade for an installed RouterOS
node. A new Tailscale version needs a matched client **and** boot image,
because the image checks that client's SHA-256 on every start. Do not
replace only the binary or delete the state directory to force a reinstall.
Keep the working installation until a tested update procedure is available.
The Linux, macOS and ASUS update commands do not apply inside this container.

## Build and test

Run `python build.py` in this directory with the [build prerequisites](MANUAL.md#local-build).
Then `python release.py OWNER/REPO TAG` generates `out/install.rsc`, writes
`out/SHA256SUMS` and prints the command for your release. RouterOS 7.23.8
rejects the large redirect headers on GitHub release downloads. The wizard
uses a separate distribution tag on raw.githubusercontent.com.

To publish your own build, review the outputs, run
`python release.py OWNER/REPO TAG --stage-files` and inspect
`git ls-tree -r TAG-files`. This creates a local tag with exactly six files
in a parentless commit. Push only that tag to your distribution repository
with `git push origin refs/tags/TAG-files`. Attach the same files to a
GitHub release at the source tag `TAG`. Use fresh tags for every change.
The source template includes the standalone RouterOS
scripts at packaging time. Only the generated installer is executable.
The boot image is assembled from [Alpine Linux](https://gitlab.alpinelinux.org/alpine/aports/-/tree/3.24-stable/main)
packages listed in the [Dockerfile](Dockerfile). The client is built from
[the pinned fork](https://github.com/LiuTangLei/tailscale/tree/0c9ba95148691c940c355a3c388daf5de9460432)
with Go 1.27.4, `GOARM=7`, the feature list in `build.py`, and published
WireGuard v0.0.36, QUIC v0.66.0-quic.1 and uTLS v1.8.3-quic.1 dependencies.
Run the shell tests in an offline disposable container from this directory.

```sh
docker run --rm --network none --read-only --cap-drop ALL --tmpfs /tmp:rw,exec -v "$PWD:/src:ro" alpine:3 /bin/sh /src/test.sh
```
