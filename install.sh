#!/bin/sh
# Portable entry point; ASUS firmware does not require Bash.
set -eu
umask 077
case ":${PATH:-}:" in *:/usr/sbin:*) ;; *) PATH="${PATH:+$PATH:}/usr/sbin";; esac
case ":${PATH:-}:" in *:/sbin:*) ;; *) PATH="${PATH:+$PATH:}/sbin";; esac
export PATH

die() { printf '%s\n' "Tailscale installer: $*" >&2; exit 1; }
usage() {
    cat <<'EOF'
Usage: /bin/sh install.sh [OPTIONS]
Detect ASUS stock/Merlin, Linux or macOS and run its installer.

ASUS:        --no-menu, --mirror PREFIX
Linux/macOS: --version TAG, --pre-release, --mirror PREFIX, --uninstall
All:         --help, -h

ASUS requires ARM64/ARMv7 and uses automatic download mirrors.
Stock firmware needs an existing fwtool custom-init or Entware startup hook.
EOF
}

for option do
    case "$option" in --help|-h) usage; exit 0;; esac
done

case "$(uname -s)" in
    Linux)
        if [ -d /jffs ] && type nvram >/dev/null 2>&1 &&
           [ -n "$(nvram get productid 2>/dev/null)" ]; then
            platform=asus
        else
            platform=linux
        fi;;
    Darwin) platform=macos;;
    *) die 'supported systems: ASUS stock/Merlin, Linux and macOS';;
esac

# Update these pins together with their reviewed platform installers.
case "$platform" in
    linux) expected=d49a9a2d8cc79bea90bdb43bf210a22c73aab704125edde356807b4dab4391df;;
    macos) expected=0572454ef08c471b7f30e0f164a9b1b0cb8e37571c6dabbb6378eaa6cd59a0db;;
    asus) expected=248704037b5ed1aced99154ec402f54c2d2162a56efcb3de458ffe15f4650183;;
esac
checksum() {
    if type sha256sum >/dev/null 2>&1; then
        sha256sum <"$1" | awk '{print $1}'
    elif type shasum >/dev/null 2>&1; then
        shasum -a 256 <"$1" | awk '{print $1}'
    elif type openssl >/dev/null 2>&1; then
        openssl dgst -sha256 <"$1" | awk '{print $NF}'
    else
        die 'a SHA-256 tool is required'
    fi
}

if [ "$platform" = asus ]; then
    url=https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/download/v1.106.4-r3/install-asus.sh
    interpreter=/bin/sh
    shebang='#!/bin/sh'
    sources='https://gh-proxy.org https://ghfast.top direct'
    # A custom mirror never supplies this root script. It is exported to the
    # release-pinned installer for checksum-verified assets.
    asus_mirror=${TS_ASUS_MIRROR:-}
    no_menu=false
    want_mirror=false
    for option do
        if [ "$want_mirror" = true ]; then
            asus_mirror=$option
            want_mirror=false
        else
            case "$option" in
                --no-menu) no_menu=true;;
                --mirror) want_mirror=true;;
                *) die "ASUS supports --no-menu and --mirror; manage updates, rollback and uninstall through its menu ($option is not supported)";;
            esac
        fi
    done
    [ "$want_mirror" = false ] || die '--mirror requires an HTTPS prefix'
    if [ -n "$asus_mirror" ]; then
        case "$asus_mirror" in
            https://*[!a-zA-Z0-9./:_~-]*) die '--mirror requires an HTTPS prefix';;
            https://?*) TS_ASUS_MIRROR=${asus_mirror%/}; export TS_ASUS_MIRROR;;
            *) die '--mirror requires an HTTPS prefix';;
        esac
    fi
    set --
    [ "$no_menu" = false ] || set -- --no-menu
else
    type bash >/dev/null 2>&1 || die 'Bash is required on Linux/macOS'
    url=https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-$platform.sh
    interpreter=bash
    shebang='#!/usr/bin/env bash'
    sources='direct https://gh-proxy.org https://ghfast.top'
    # Keep the native installer arguments intact, including a custom mirror.
    want_mirror=false
    for option do
        if [ "$want_mirror" = true ]; then
            case "$option" in
                https://*[!a-zA-Z0-9./:_~-]*) die '--mirror requires an HTTPS prefix';;
                https://?*) sources="${option%/} $sources";;
                *) die '--mirror requires an HTTPS prefix';;
            esac
            want_mirror=false
        elif [ "$option" = --mirror ]; then
            want_mirror=true
        fi
    done
    [ "$want_mirror" = false ] || die '--mirror requires an HTTPS prefix'
fi
type curl >/dev/null 2>&1 || die 'curl is required'

work=${TMPDIR:-/tmp}/tailscale-awg-install.$$
mkdir "$work" || die 'cannot create a private temporary directory'
trap 'rm -rf "$work"' 0
trap 'exit 130' INT
trap 'exit 143' TERM HUP

for source in $sources; do
    case "$source" in direct) target=$url;; *) target=$source/$url;; esac
    rm -f "$work/install.part"
    if ! curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --tlsv1.2 \
        --connect-timeout 5 --max-time 30 "$target" -o "$work/install.part"; then
        continue
    fi
    if [ "$(checksum "$work/install.part")" != "$expected" ]; then
        printf '%s\n' 'Tailscale installer: unexpected SHA-256, skipping this source' >&2
        continue
    fi
    first_line=''
    IFS= read -r first_line <"$work/install.part" || true
    if [ "$first_line" != "$shebang" ] || ! "$interpreter" -n "$work/install.part"; then
        printf '%s\n' 'Tailscale installer: invalid mirror response; trying another source' >&2
        continue
    fi
    mv "$work/install.part" "$work/install.sh"
    # Run once. A backend failure must never trigger a second installation.
    "$interpreter" "$work/install.sh" "$@"
    exit $?
done
die 'could not download the installer; no installation was started'
