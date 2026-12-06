#!/bin/sh
# First boot only. Exchange short progress messages with the local RouterOS
# terminal over the private state mount. Never forward CLI output or AWG keys.
set -eu
umask 077
cd /var/lib/tailscale
bb=/bin/busybox
pid=
status() {
    printf '%s' "$1" > progress.new
    "$bb" mv -f progress.new progress
}
stop() {
    if [ -n "$pid" ]; then
        kill "$pid" 2>/dev/null || :
        wait "$pid" 2>/dev/null || :
        pid=
    fi
}
cleanup() {
    "$bb" rm -f /tmp/login login.url
    stop
}
trap cleanup EXIT
trap 'exit 1' TERM INT
fail() { status "error $1"; exit 1; }
start() {
    "$@" &
    pid=$!
    for i in $("$bb" seq 1 30); do
        kill -0 "$pid" 2>/dev/null || fail "Daemon stopped. Check TUN and memory."
        if tailscale status --json >/dev/null 2>&1; then return; fi
        sleep 1
    done
    fail "Local daemon timeout."
}
node_ip() {
    tailscale ip -4 2>/dev/null | awk '/^100[.][0-9]+[.][0-9]+[.][0-9]+$/ {print; exit}'
}

status "Starting Tailscale"
start "$@"
if [ -z "$(node_ip)" ]; then
    status "Waiting for Tailscale login"
    /ctl login
    for i in $("$bb" seq 1 300); do
        [ -z "$(node_ip)" ] || break
        if [ ! -f login.url ]; then
            url=$(/ctl link 2>/dev/null | head -n 1)
            if [ -n "$url" ]; then
                printf '%s' "$url" > login.tmp
                "$bb" mv login.tmp login.url
            fi
        fi
        sleep 2
    done
fi
"$bb" rm -f login.url /tmp/login
node=$(node_ip)
[ -n "$node" ] || fail "Login timed out. Restart setup to retry."
printf '%s' "$node" > node.ip
if [ ! -f synced ]; then
    status "Syncing AWG with $TS_EXIT"
    ok=no
    for i in 1 2 3; do
        if /ctl sync >/dev/null 2>&1; then ok=yes; break; fi
        sleep 3
    done
    [ "$ok" = yes ] || fail "AWG sync failed. Check exit IP, transport and peer access."
    stop
    : > synced
    start "$@"
fi
status "Checking exit routes and DNS"
ok=no
for i in 1 2 3 4 5; do
    if /ctl use-exit >/dev/null 2>&1 && /ctl check >/dev/null 2>&1; then ok=yes; break; fi
    sleep 4
done
[ "$ok" = yes ] || fail "Exit check failed. Check exit approval, forwarding, ACLs and DNS."
if [ "${TS_ADVERTISE:-no}" = yes ]; then
    /ctl advertise >/dev/null 2>&1 || fail "Subnet advertisement failed."
fi
[ -s tailscaled.state ] || fail "Missing node state."
[ "$(node_ip)" = "$node" ] || fail "Node address changed during setup."
status ready
wait "$pid"
