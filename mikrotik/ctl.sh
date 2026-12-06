#!/bin/sh
set -eu
umask 077
case "${1:-}" in
    login)
        # Keep the one-time sign-in URL out of RouterOS container logs.
        /bin/busybox rm -f /tmp/login
        tailscale up --accept-dns=false --accept-routes=false --netfilter-mode=off \
            --hostname="${TS_HOSTNAME:-routeros-awg}" --timeout=10m </dev/null >/tmp/login 2>&1 &
        ;;
    link) grep -Eo 'https://login\.tailscale\.com/a/[a-zA-Z0-9_-]+' /tmp/login ;;
    peers) tailscale status | awk -v dst="$TS_EXIT" 'NR==1 || $1==dst' ;;
    sync)
        # Select the requested peer from the same interactive discovery run.
        # Do not print or store the received profile in terminal/log output.
        /bin/busybox rm -f /tmp/answer
        /bin/busybox mkfifo /tmp/answer
        trap '/bin/busybox rm -f /tmp/answer' EXIT
        exec 3<>/tmp/answer
        /bin/busybox timeout 60 tailscale awg sync --no-restart <&3 2>&1 | awk -v dst="$TS_EXIT" '
          $1 ~ /^[1-9][0-9]*[.]$/ && $2=="Sync" && $3=="from" && $NF=="("dst")" && !sent {
            print int($1) > "/tmp/answer"; print "y" > "/tmp/answer"; close("/tmp/answer"); sent=1
          }
          /Configuration synced|configuration synced/ {ok=1}
          END {if (sent && ok) {print "Profile synced. Restart the container.";exit 0};
               print "Could not sync from the selected exit node.";exit 1}'
        ;;
    use-exit) tailscale set --exit-node="$TS_EXIT" --exit-node-allow-lan-access=true ;;
    advertise) tailscale set --advertise-routes="$TS_LAN" ;;
    check)
        tailscale ping --tsmp --c=2 --timeout=5s "${TS_EXIT:?Missing exit node}"
        # TSMP still succeeds when the exit firewall drops forwarded traffic.
        for dst in 9.9.9.9 1.1.1.1; do
            route=$(ip -4 route get "$dst")
            printf '%s\n' "$route"
            if ! printf '%s\n' "$route" | grep -Eq '(^|[[:space:]])dev tailscale0([[:space:]]|$)'; then
                echo "Unexpected path to $dst. Check the selected exit before routing clients." >&2
                exit 1
            fi
        done
        if ! /bin/busybox timeout 8 /bin/busybox nslookup example.com 1.1.1.1 >/dev/null; then
            echo "Exit DNS probe failed. Check forwarding, exit firewall and DNS policy." >&2
            exit 1
        fi
        echo "Peer, IPv4 routes and DNS probe passed. Verify the public IP separately."
        ;;
    *) echo 'Usage: /ctl login|link|peers|sync|use-exit|advertise|check'; exit 1 ;;
esac
