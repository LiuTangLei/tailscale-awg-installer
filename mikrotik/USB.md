# Moving a manual RAM trial to USB

Skip this page for a fresh [one-line installation](README.md). The wizard
already runs from USB and initializes a new identity there.

This example moves a working ARMv7 RAM trial to a mounted ext4 drive on
RouterOS 7.23.8. Keep a separate local management session. Back up the node
privately. Check the names with `/disk/print`, `/interface/print` and
`/container/print`. A hub can change the disk slot and LTE interface. The
example uses usb2-part1, lte2, 192.168.3.0/24 and an unused tsawg directory.
Do not format the drive. Treat physical access to the drive as access to the
node identity. The state file is private to root, with no disk encryption here.

## Prepare the drive

Run the [local build and server](MANUAL.md#local-build) on a trusted PC.
Replace the server IP. Stop on any error. Verify the archive using the same
block digest as in the RAM instructions, with the new path. The image checks
the separate client binary against the embedded SHA-256 on each start.

```routeros
/file/add name=usb2-part1/tsawg type=directory
/file/add name=usb2-part1/tsawg/bin type=directory
/file/add name=usb2-part1/tsawg/state type=directory
/tool/fetch url="http://192.168.1.10:9866/boot.tar" dst-path=usb2-part1/tsawg/boot.tar duration=2m
/tool/fetch url="http://192.168.1.10:9866/client" dst-path=usb2-part1/tsawg/bin/tailscaled duration=2m
```

Keep the state transfer local to RouterOS. The two nodes must never run at
the same time. Set the optional WebFig environment and router rules from
[the manual guide](MANUAL.md#optional-webfig-over-tailscale) once. Check that
the staging names and /30 networks below are unused. A USB-backed process
hit the 16 MiB trial limit on this device. Use a 32 MiB limit and monitor
both container memory and free system RAM.

```routeros
/file/copy "tsram/root/var/lib/tailscale/tailscaled.state" name="usb2-part1/tsawg/state/tailscaled.state"
/container/envs/add list=tsram-env key=TS_REQUIRE_STATE value="1"
/container/mounts/add list=tsusb-mount src="/usb2-part1/tsawg/bin" dst="/opt/ts"
/container/mounts/add list=tsusb-mount src="/usb2-part1/tsawg/state" dst="/var/lib/tailscale"
/interface/veth/add name=tsusb-stage address=172.18.25.2/30 gateway=172.18.25.1
/interface/veth/add name=tsram-park address=172.18.26.2/30 gateway=172.18.26.1
/container/add name=tsawg-usb file=usb2-part1/tsawg/boot.tar interface=tsusb-stage root-dir=usb2-part1/tsawg/root layer-dir=usb2-part1/tsawg/layers mountlists=tsusb-mount envlists=tsram-env dns=1.1.1.1,9.9.9.9 memory-max=33554432 start-on-boot=no logging=no
/container/print where name="tsawg-usb"
```

Wait for extraction to finish and the USB container to be stopped. Stop
the RAM container and wait for its stopped flag. Compare the state inside
RouterOS without printing it. If verification fails, keep the USB node
stopped and resume the RAM client on its original interface.

```routeros
/container/stop [find where name="tsawg-test"]
/container/print where name="tsawg-test"
{
    :local old [/container/find where name="tsawg-test" and stopped=yes]
    :local new [/container/find where name="tsawg-usb" and stopped=yes]
    :if ([:len $old]!=1 || [:len $new]!=1) do={:error "Both clients must be stopped"}
    :local src "tsram/root/var/lib/tailscale/tailscaled.state"
    :local dst "usb2-part1/tsawg/state/tailscaled.state"
    :if ([/file/get $src size]<500 || [:len [/file/get $src contents]]!=[/file/get $src size] || [/file/get $src contents]!=[/file/get $dst contents]) do={:error "State mismatch"}
    /container/set $old interface=tsram-park
    /container/set $new interface=tsawg-veth
    /container/start $new
}
```

Check `tailscale ip -4`, `/ctl check`, a real client connection and the
approved subnet. Verify WebFig from an authorized and an unauthorized device.
For rollback before cleanup, stop the USB client, wait for it to stop, move
it back to tsusb-stage, restore tsawg-veth to the RAM client and start only
that client. Never run a stale duplicate after a key rotation.

## Boot policy

After verification set `/container/set [find where name="tsawg-usb"] start-on-boot=yes`.
This setting can restart the container. Wait for the running flag again.
Disable any superseded VPN startup and LAN policy that could intercept
traffic. Keep independent DNS and time synchronization on the router.
For a modem, check the [WAN list and failover test](README.md#reboot-and-lte-failover).

Review [usb-watch.rsc](usb-watch.rsc), adapt its slot and LAN, and upload it
to the tsawg directory on the USB disk.
It assumes the full dynamic LAN trial is enabled. It replaces that flag
with a persistent range and checks the disk every 10 seconds. With the
drive mounted, tunnel failure blocks public IPv4 for the selected LAN.
**With no drive, clients and DNS fall back to ordinary WAN** after a
30-second boot grace period and the next check. Reattachment restores the
policy. Keep hub ports fixed. Only attach trusted media. The watcher tests
the configured slot and filesystem, not the identity of the physical drive.

```routeros
/import file-name=usb2-part1/tsawg/usb-watch.rsc verbose=yes dry-run
/import file-name=usb2-part1/tsawg/usb-watch.rsc
/system/scheduler/print where name="tsusb-watch"
/ip/firewall/address-list/print where list="TSRAM-live"
```

For a deliberate return to WAN, disable the watcher first, then the
persistent LAN entry. This leaves management and subnet access independent.

```routeros
/system/scheduler/disable [find where name="tsusb-watch"]
/ip/firewall/address-list/disable [find where list="TSRAM-live" and comment="TSUSB LAN enabled"]
```
