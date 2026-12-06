#!/bin/sh
# Optional WebFig access. Keep the original peer IP for RouterOS input filtering.
set -eu
set -f
mode=${1:-apply}
case "$mode" in apply|remove) ;; *) exit 2 ;; esac
if [ -z "${TS_WEBFIG_NODE:-}${TS_WEBFIG_ADMINS:-}" ]; then exit 0; fi
: "${TS_WEBFIG_NODE:?Missing Tailscale node IPv4}"
: "${TS_WEBFIG_ADMINS:?Missing WebFig client addresses}"

# Only canonical individual Tailscale IPv4 addresses, never names or ranges.
printf '%s\n' "$TS_WEBFIG_NODE,$TS_WEBFIG_ADMINS" | awk -F, '
    NR != 1 || NF < 2 {exit 1}
    {
        for (i = 1; i <= NF; i++) {
            if (split($i, a, /[.]/) != 4 || seen[$i]++) exit 1
            for (j = 1; j <= 4; j++)
                if (a[j] !~ /^(0|[1-9][0-9]?[0-9]?)$/ || a[j]+0 > 255) exit 1
            if (a[1] != 100 || a[2]+0 < 64 || a[2]+0 > 127) exit 1
        }
    }'
case "$TS_WEBFIG_NODE" in *,*) exit 1 ;; esac
link=$(ip -4 route show default | awk '/^default via / {print $5;exit}')
gw=$(ip -4 route show default | awk '/^default via / {print $3;exit}')
test -n "$link" && test -n "$gw" && test "$link" != tailscale0 || exit 1

rule() {
    table=$1 chain=$2
    shift 2
    if iptables-legacy -t "$table" -C "$chain" "$@" 2>/dev/null; then
        if [ "$mode" = remove ]; then iptables-legacy -t "$table" -D "$chain" "$@"; fi
    elif [ "$mode" = apply ]; then
        iptables-legacy -t "$table" -A "$chain" "$@"
    fi
}

IFS=,
for peer in $TS_WEBFIG_ADMINS; do
    rule filter FORWARD -i "$link" -o tailscale0 -p tcp -s "$gw" --sport 80 -d "$peer" \
        -m conntrack --ctstate ESTABLISHED -j ACCEPT
    rule filter FORWARD -i tailscale0 -o "$link" -p tcp -s "$peer" -d "$gw" --dport 80 \
        -m conntrack --ctstate DNAT -j ACCEPT
    rule nat PREROUTING -i tailscale0 -p tcp -s "$peer" -d "$TS_WEBFIG_NODE" --dport 8080 \
        -j DNAT --to-destination "$gw:80"
done
