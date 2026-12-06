# syntax=docker/dockerfile:1
# Only the package manager runs on the build host. No ARM emulator required.
FROM --platform=$BUILDPLATFORM alpine:3.24@sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6 AS prep
ARG BINARY_SHA256
COPY init.sh ctl.sh webfig.sh enroll.sh /scripts/
RUN set -eu; test "${#BINARY_SHA256}" = 64; \
    cp -L /usr/share/apk/keys/armv7/* /etc/apk/keys/; \
    mkdir -p /rootfs/etc/apk; cp -a /etc/apk/keys /rootfs/etc/apk/keys; \
    apk --root /rootfs --arch armv7 --initdb --no-scripts --keys-dir /etc/apk/keys \
      --repositories-file /etc/apk/repositories add --no-cache busybox iproute2-minimal iptables iptables-legacy ca-certificates-bundle; \
    cd /rootfs; mkdir -p bin sbin tmp run var/run/tailscale var/lib/tailscale opt/ts dev/net; \
    chmod 1777 tmp; \
    for name in sh cat chmod sha256sum awk sed grep cut printf tr sleep head tail mkdir ln readlink; do ln -sf /bin/busybox bin/$name; done; \
    for name in iptables ip6tables; do ln -sf /usr/sbin/$name-legacy sbin/$name; done; \
    test -f usr/lib/xtables/libxt_conntrack.so; \
    ln -s /opt/ts/tailscaled bin/tailscale; \
    for name in init ctl webfig enroll; do cp /scripts/$name.sh $name; chmod 755 $name; done; \
    printf '%s  /opt/ts/tailscaled\n' "$BINARY_SHA256" > etc/client.sha256; \
    rm -rf etc/apk var/cache/apk lib/apk usr/share/apk usr/share/man usr/share/doc

FROM scratch
COPY --from=prep /rootfs/ /
ENV PATH=/sbin:/bin:/usr/sbin:/usr/bin GOMAXPROCS=1 GOMEMLIMIT=8MiB GOGC=25 \
    TS_NO_LOGS_NO_SUPPORT=true TS_DEBUG_FIREWALL_MODE=iptables XTABLES_LOCKFILE=/tmp/xtables.lock
ENTRYPOINT ["/init"]
