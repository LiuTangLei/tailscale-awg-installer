#!/bin/sh
# Authenticate the separate ARM binary before starting it from USB or tmpfs.
set -eu
umask 077
sha256sum -c /etc/client.sha256
chmod 755 /opt/ts/tailscaled
test -c /dev/net/tun || { echo "TUN unavailable"; exit 1; }
: "${TS_LAN:?Missing LAN IPv4 prefix}"
chmod 700 /var/lib/tailscale
if [ -s /var/lib/tailscale/tailscaled.state ]; then
    chmod 600 /var/lib/tailscale/tailscaled.state
elif [ "${TS_REQUIRE_STATE:-0}" = 1 ] && [ ! -f /var/lib/tailscale/enroll ]; then
    echo "Missing existing node state. Refusing to create a new identity." >&2
    exit 1
fi
iface=$(ip -4 route show default | awk '/^default via / {print $5;exit}')
gw=$(ip -4 route show default | awk '/^default via / {print $3;exit}')
test -n "$iface" && test -n "$gw"
# The namespace belongs to this container. Never forward back out the uplink.
ipt() { iptables-legacy "$@"; }
ipt -P FORWARD DROP
ipt -F FORWARD
ipt -t nat -F POSTROUTING
ipt -A FORWARD -i "$iface" -s "$TS_LAN" -o tailscale0 -j ACCEPT
ipt -A FORWARD -i tailscale0 -d "$TS_LAN" -o "$iface" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ipt -A FORWARD -i tailscale0 -s 100.64.0.0/10 -d "$TS_LAN" -o "$iface" -j ACCEPT
ipt -t nat -A POSTROUTING -s "$TS_LAN" -o tailscale0 -j MASQUERADE
ipt -t nat -A POSTROUTING -s 100.64.0.0/10 -d "$TS_LAN" -o "$iface" -j MASQUERADE
ip -4 route replace "$TS_LAN" via "$gw" dev "$iface"
# LAN sits one hop behind the container, outside the connected /30.
ip -4 rule del priority 5010 to "$TS_LAN" lookup main 2>/dev/null || true
ip -4 rule add priority 5010 to "$TS_LAN" lookup main
if [ "$(cat /proc/sys/net/ipv4/ip_forward)" != 1 ]; then
    echo 1 > /proc/sys/net/ipv4/ip_forward
fi
set -- /opt/ts/tailscaled --no-logs-no-support --tun=tailscale0 --port=41641 \
    --statedir=/var/lib/tailscale --socket=/var/run/tailscale/tailscaled.sock
if [ -f /var/lib/tailscale/enroll ]; then
    exec /bin/sh /enroll "$@"
fi
/bin/sh /webfig || echo "WebFig forwarding setup failed" >&2
exec "$@"
