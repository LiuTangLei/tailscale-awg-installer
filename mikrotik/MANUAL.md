# Manual build and single-boot RAM trial

Experimental local build of [LiuTangLei/tailscale v1.106.4](https://github.com/LiuTangLei/tailscale/tree/0c9ba95148691c940c355a3c388daf5de9460432).
For a new USB installation use the [RouterOS wizard](README.md).
To build your own files, run the following tools on a separate PC.
This trial uses kernel TUN, a single multicall client, and a small Alpine root.
The binary lives outside the image so extraction does not require two copies in RAM.

The contributor tested the v1.104.7 RAM trial on hAP ac2, RouterOS 7.23.8 ARM,
with the container package enabled and about 48 MiB RAM free before starting.
These RouterOS commands have not been rerun on hardware with v1.106.4.
Use the RAM trial for one boot, or follow
[USB storage and startup](USB.md) for persistent files and an existing login.
The trial loses its tmpfs contents on reboot. RouterOS keeps the configuration
records. The local build never uploads files.

## Local build

From this directory, with Python 3.10+, Git, Go with toolchain download enabled,
and Docker Buildx using Linux containers:

```sh
python build.py
python serve.py 192.168.1.10 192.168.1.20
```

Replace the addresses with the PC and router addresses on the same trusted LAN.
The temporary HTTP server serves only the two build artifacts to the specified
IPv4 source and stops after both transfers or 15 minutes. No private keys are
included. Do not expose the server to the internet.

## RouterOS terminal (RAM trial)

Check for conflicts first. The example reserves tsram, tsawg-test, tsawg-veth,
tsram-env, tsram-mount and 172.18.24.0/30. Adapt the LAN prefix and exit IP.
Keep a management path outside the test LAN. Leave unrelated containers alone.

```routeros
/disk/add type=tmpfs slot=tsram tmpfs-max-size=32M
/disk/print detail where slot="tsram"
/file/print where name="tsram"
```

Continue only if mounted as a tmpfs disk. Replace the PC address below.

```routeros
/tool/fetch url="http://192.168.1.10:9866/boot.tar" dst-path="tsram/boot.tar" duration=30s
:local f "tsram/boot.tar"; :local n [/file/get $f size]; :local h ""; :for i from=0 to=($n - 1) step=32768 do={:local s ([/file/read file=$f offset=$i chunk-size=32768 as-value]->"data"); :set h ($h . [:convert $s transform=sha512 to=raw])}; :put [:convert $h transform=sha512 to=hex]
```

**Stop on any error or digest mismatch.** Compare the whole last line with the
boot archive block digest printed by the local build. The verified image checks
the separate client's SHA-256 on every start. Change the uplink name if needed.
These rules assume an existing WAN masquerade and a normal RouterOS firewall.

```routeros
/file/add name="tsram/bin" type=directory
/interface/veth/add name=tsawg-veth address=172.18.24.2/30 gateway=172.18.24.1 comment="TSRAM veth"
/ip/address/add interface=tsawg-veth address=172.18.24.1/30 comment="TSRAM gateway"
/container/mounts/add list=tsram-mount src="/tsram/bin" dst="/opt/ts"
/container/envs/add list=tsram-env key=TS_LAN value="192.168.3.0/24"
/container/envs/add list=tsram-env key=TS_EXIT value="100.100.100.101"
{
  :local pos [:pick [/ip/firewall/filter/find where dynamic=no] 0]
  /ip/firewall/filter/add chain=input in-interface=tsawg-veth action=drop comment="TSRAM no router access" place-before=$pos
  /ip/firewall/filter/add chain=forward in-interface=tsawg-veth out-interface-list=WAN src-address=172.18.24.2 action=accept comment="TSRAM uplink" place-before=$pos
  /ip/firewall/filter/add chain=forward out-interface=tsawg-veth dst-address=172.18.24.2 connection-state=established,related action=accept comment="TSRAM replies" place-before=$pos
  /ip/firewall/filter/add chain=forward in-interface=tsawg-veth action=drop comment="TSRAM inbound guard" place-before=$pos
  /ip/firewall/filter/add chain=forward out-interface=tsawg-veth action=drop comment="TSRAM outbound guard" place-before=$pos
}
/container/add name=tsawg-test file=tsram/boot.tar interface=tsawg-veth root-dir=tsram/root layer-dir=tsram/layers mountlists=tsram-mount envlists=tsram-env dns=1.1.1.1,9.9.9.9 memory-max=16777216 start-on-boot=no logging=no comment="TSRAM RAM-only test"
/container/print where name="tsawg-test"
```

Wait until extraction succeeds and the container is stopped. Remove only the
verified temporary archive and fetch the binary. Check memory before starting.

```routeros
/file/remove [find where name="tsram/boot.tar"]
/tool/fetch url="http://192.168.1.10:9866/client" dst-path="tsram/bin/tailscaled" duration=2m
/system/resource/print
/container/start [find where name="tsawg-test"]
/container/print where name="tsawg-test"
/container/shell [find where name="tsawg-test"]
```

In the container shell run `/ctl login`, then `/ctl link`. Open the temporary
URL privately and authorize only the expected node. Keep container logging off.
Check `/ctl peers`, then use `/ctl sync` to select the configured peer by its
Tailscale IPv4 address. If sync succeeds, exit the shell and restart only this
container. In the new shell run `/ctl use-exit` and `/ctl check`. Verify the exit
and local connectivity before enabling forwarding for any LAN client.

The check tests peer connectivity, IPv4 routes and a DNS query via the tunnel.
Confirm the public IPv4 matches the exit separately. A successful TSMP ping alone
can hide a forwarding block. If the exit uses an allowlist such as TailTrust,
review the permissions before trusting the node's exact Tailscale IPv4. A trust
entry may also grant access to the exit's LAN and management ports. Remove stale
entries when deleting or renumbering a node.

## Optional WebFig over Tailscale

Off by default. This feature is independent of subnet route acceptance and
exit selection. Use the node's Tailscale IPv4 on port 8080. Only the specified
peers can reach the existing RouterOS HTTP service on port 80 through this
forward. WebFig still requires a RouterOS login. Other HTTP functions such as
REST may also be available with appropriate RouterOS credentials.

Use your real Tailscale IPv4 addresses in place of these examples. Set the
node and a comma-separated list of individual admin devices, without spaces.
Check that the example /30 and the RouterOS service restrictions match your
setup. Keep a local login available during configuration.

```routeros
/container/envs/add list=tsram-env key=TS_WEBFIG_NODE value="100.64.0.10"
/container/envs/add list=tsram-env key=TS_WEBFIG_ADMINS value="100.64.0.11,100.64.0.12"
```

Upload the reviewed `webfig.rsc` to tsram. Check its dry run, then import once.
The script adds an input rule and a return /32 route via the container for
each admin. It does not enable a service or change access from WAN. The
container matches both the incoming Tailscale interface and the exact source
and destination. It preserves the peer IP so RouterOS can check it again.

```routeros
/import file-name=tsram/webfig.rsc verbose=yes dry-run
/import file-name=tsram/webfig.rsc
```

Start the updated image with the new environment. For an existing updated
container, restart it from a local session. Open `http://100.64.0.10:8080/`
from an allowed device. Check that a different peer is denied. The Tailscale
tunnel protects the connection up to the container. The local veth hop uses
HTTP. RouterOS stores the rules and environment across reboots. The RAM client
must be redeployed after power loss. Do not re-import existing rules.

To revoke access, start from a local session, remove the two kinds of records
below, then run `/bin/sh /webfig remove` in the container before removing both
WebFig variables from tsram-env. Recheck trust when a peer is renumbered.

```routeros
/ip/firewall/filter/remove [find where comment="TSRAM WebFig" and chain=input]
/ip/route/remove [find where comment="TSRAM WebFig" and gateway=172.18.24.2]
```

## Optional inbound access to the LAN

Review [tailnet access rules](https://tailscale.com/docs/features/subnet-routers)
first. A permissive policy can expose every device on the advertised subnet to
every member of the tailnet. For the example topology, add this rule once in
RouterOS. It permits forwarded traffic to the LAN. Router input stays blocked.

```routeros
{
  :local guard [/ip/firewall/filter/find where comment="TSRAM inbound guard"]
  :if ([:len $guard]!=1 || [:len [/ip/firewall/filter/find where comment="TSRAM subnet"]]!=0) do={:error "Check TSRAM firewall rules"}
  /ip/firewall/filter/add chain=forward action=accept in-interface=tsawg-veth out-interface=bridge src-address=172.18.24.2 dst-address=192.168.3.0/24 connection-state=new,established,related comment="TSRAM subnet" place-before=$guard
}
```

Run `/ctl advertise` in the container. Approve only the intended subnet in
Tailscale Machines. Test a LAN device from a remote tailnet client that accepts
subnet routes, e.g. a phone on mobile data. The exit itself need not accept
routes for this. LAN devices see the container address because it applies SNAT.
Check `/ip/firewall/filter/print stats where comment="TSRAM subnet"` in RouterOS.
To withdraw access, disable the route in Machines, clear the advertisement with
`tailscale set --advertise-routes=` in this dedicated client and remove the
specific `TSRAM subnet` rule.

## Optional IPv4 internet for LAN clients

The standalone scripts target 192.168.3.1/24 on bridge and existing WAN NAT.
They reserve the TSRAM names and to-tsram routing table.
Review both scripts for your topology. Exclude these flows from FastTrack and
check IPv6 separately. The trial only covers IPv4. Upload the two reviewed
`.rsc` files into the mounted tsram disk. Run these commands one at a time.
Stop if either dry run fails or the table's primary route is inactive.

```routeros
/import file-name=tsram/lan-stage.rsc verbose=yes dry-run
/import file-name=tsram/lan-rollback.rsc verbose=yes dry-run
/import file-name=tsram/lan-stage.rsc
/ip/route/print detail where routing-table=to-tsram
```

Enable the test once for this boot. Use a single LAN /32 first if preferred.

```routeros
/ip/firewall/address-list/add list=TSRAM-live address=192.168.3.0/24 dynamic=yes comment="TSRAM LAN enabled"
/ip/firewall/filter/print stats where comment~"^TSRAM LAN "
```

Check a new client connection and its reply on both routers. Public IPv4 goes
to the exit. Local ranges listed in TSRAM-local keep their usual routes.
Client DNS sent to 192.168.3.1 on UDP/TCP port 53 goes to 1.1.1.1 through the
exit. The router keeps its own default route, DNS and NTP. With the dynamic
entry present, an unavailable tunnel can interrupt client internet access.
The entry disappears on reboot and clients resume the previous routing policy.

For the USB setup first disable the scheduler and persistent list entry as
described in [USB.md](USB.md). For the RAM trial remove the dynamic entry.
The second command also removes the staged policy and USB scheduler.
Inbound subnet access remains separate.

```routeros
/ip/firewall/address-list/remove [find where list="TSRAM-live" and comment="TSRAM LAN enabled"]
/import file-name=tsram/lan-rollback.rsc
```

The uploaded scripts disappear with tmpfs. Re-upload the rollback script after
a reboot if needed. RouterOS keeps the configuration records, so check for
existing names before redeploying. Keep node state in a private encrypted backup
outside this repository. Restore it only to a fresh stopped instance after the
old one is offline. Check key expiry, exit selection and subnet approval again.
Never publish login URLs, node state or AWG keys.
