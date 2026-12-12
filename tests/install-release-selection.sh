#!/usr/bin/env bash
# Offline regression checks for release-tag selection and maintenance pinning.
# Functions are extracted from the installers so no download or system change
# happens here.
set -euo pipefail

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
helpers="$work/helpers.sh"

extract_function() {
	local file="$1" name="$2"
	awk -v name="${name}" '
		$0 ~ "^" name "\\(\\) \\{" { inside = 1 }
		inside { print }
		inside && /^}/ { exit }
	' "${file}" >>"${helpers}"
}

load_helpers() {
	local file="$1"
	shift
	: >"${helpers}"
	local name
	for name in "$@"; do
		extract_function "${file}" "${name}"
	done
	# shellcheck source=/dev/null
	source "${helpers}"
}

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

assert_eq() {
	local actual="$1" expected="$2" label="$3"
	[[ ${actual} == "${expected}" ]] || fail "${label}: got '${actual}', expected '${expected}'"
}

assert_newer() {
	local candidate="$1" current="$2"
	tag_is_newer_than "${candidate}" "${current}" || fail "${candidate} should rank above ${current}"
}

assert_not_newer() {
	local candidate="$1" current="$2"
	if tag_is_newer_than "${candidate}" "${current}"; then
		fail "${candidate} should not rank above ${current}"
	fi
}

run_bash_selection_checks() {
	local file="$1" label="$2"
	load_helpers "${file}" \
		version_parts maintenance_number tag_is_newer_than version_at_least \
		select_highest_version_tag extract_release_tags_by_prerelease \
		release_asset_sha256

	assert_newer v1.106.4-r2 v1.106.4-r1
	assert_not_newer v1.106.4-r1 v1.106.4-r2
	assert_newer v1.106.4-r10 v1.106.4-r9
	assert_newer v1.106.4-r1 v1.106.4
	assert_not_newer v1.106.4 v1.106.4-r1
	assert_newer v1.106.5-r1 v1.106.4-r99
	assert_not_newer v1.106.4-r99 v1.106.5
	assert_newer v1.106.4-r1 v1.104.7

	assert_eq "$(printf 'v1.106.4-r1\nv1.106.4-r10\nv1.106.4-r2\nv1.106.4\n' | select_highest_version_tag)" \
		'v1.106.4-r10' "${label}: numeric maintenance selection"
	assert_eq "$(printf 'v1.106.4\nv1.106.4-r2\n' | select_highest_version_tag)" \
		'v1.106.4-r2' "${label}: maintenance release beats plain base"
	assert_eq "$(printf 'v1.106.4-r2\nv1.104.7\n' | select_highest_version_tag)" \
		'v1.106.4-r2' "${label}: newer base wins"

	local releases
	releases='[
  {"tag_name": "v1.106.4-r1", "prerelease": false},
  {"tag_name": "v1.106.4-r10", "prerelease": false},
  {"tag_name": "v1.106.4-r2", "prerelease": false},
  {"tag_name": "v1.106.5-rc1", "prerelease": true}
]'
	assert_eq "$(printf '%s\n' "${releases}" | extract_release_tags_by_prerelease false | select_highest_version_tag)" \
		'v1.106.4-r10' "${label}: stable JSON fallback"
	assert_eq "$(printf '%s\n' "${releases}" | extract_release_tags_by_prerelease true | select_highest_version_tag)" \
		'v1.106.5-rc1' "${label}: prerelease JSON selection"

	version_at_least v1.106.4-r2 1.102.2 || fail "${label}: version_at_least rejects maintenance tag"
	if version_at_least v1.106.4-r2 1.106.5; then
		fail "${label}: version_at_least ignores base comparison for maintenance tag"
	fi

	local metadata sha
	metadata='{"tag_name":"v1.106.4-r2","assets":[
  {"name": "tailscale-linux-armv7", "digest": "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
  {"name": "tailscaled-linux-armv7", "digest": "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}
]}'
	sha=$(release_asset_sha256 "${metadata}" tailscale-linux-armv7 v1.106.4-r2)
	assert_eq "${sha}" 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' \
		"${label}: exact asset digest"
	local compact invalid
	compact=$(jq -c '.assets |= (reverse | map({digest, name}))' <<<"$metadata")
	assert_eq "$(release_asset_sha256 "$compact" tailscale-linux-armv7 v1.106.4-r2)" "$sha" "$label: compact reordered release"
	assert_eq "$(release_asset_sha256 "$compact" tailscaled-linux-armv7 v1.106.4-r2)" \
		'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' "$label: daemon digest"
	for invalid in '.assets=[]' '.tag_name="v1.106.4-r1"' '.assets += [.assets[0]]' \
		'del(.assets[0].digest)' '.assets[0].digest="sha256:bad"' '.assets[0].digest += "\n"'; do
		if release_asset_sha256 "$(jq -c "$invalid" <<<"$metadata")" tailscale-linux-armv7 v1.106.4-r2; then
			fail "$label: accepted invalid metadata ($invalid)"
		fi
	done
	if release_asset_sha256 "$metadata$metadata" tailscale-linux-armv7 v1.106.4-r2; then
		fail "$label: accepted multiple release objects"
	fi
	# Test actual byte verification without running the file.
	load_helpers "$file" verify_release_digest sha256_file has_cmd
	log() { :; }
	err() { :; }
	ok() { :; }
	printf abc >"$work/asset"
	sha=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
	verify_release_digest "$work/asset" test "$sha" || fail "$label: rejected correct bytes"
	printf x >>"$work/asset"
	if verify_release_digest "$work/asset" test "$sha"; then fail "$label: accepted changed bytes"; fi
	if verify_release_digest "$work/asset" test ""; then fail "$label: accepted empty digest"; fi
}

# Linux-specific checks.
run_bash_selection_checks "${repo}/install-linux.sh" 'linux'

load_helpers "${repo}/install-linux.sh" \
	version_parts maintenance_number tag_is_newer_than version_at_least \
	select_highest_version_tag extract_release_tags_by_prerelease \
	release_asset_sha256 release_platform_for_arch \
	extract_official_version get_version has_cmd has_release_wget fetch_api_url fetch_release_metadata

assert_eq "$(release_platform_for_arch x86_64)" 'linux-amd64' 'linux: amd64 mapping'
assert_eq "$(release_platform_for_arch aarch64)" 'linux-arm64' 'linux: arm64 mapping'
assert_eq "$(release_platform_for_arch armv7l)" 'linux-armv7' 'linux: armv7l mapping'
assert_eq "$(release_platform_for_arch armv7)" 'linux-armv7' 'linux: armv7 mapping'
if release_platform_for_arch armv6l >/dev/null; then fail 'linux: armv6 must stay unsupported'; fi
if release_platform_for_arch armv8l >/dev/null; then fail 'linux: armv8 must stay unsupported'; fi
if release_platform_for_arch aarch64_be >/dev/null; then fail 'linux: unexpected ARM generation accepted'; fi

# An explicit maintenance tag must stay pinned and resolve only its base version.
(
	wget() { echo 'Usage: wget [-qO] URL'; }
	if has_release_wget; then fail 'linux: BusyBox wget cannot restrict API redirects'; fi
	wget() { echo '  --max-redirect=NUM'; }
	has_release_wget || fail 'linux: expected compatible wget'
)
log() { :; }
RELEASE_TAG=v1.106.4-r2
OFFICIAL_VERSION=''
get_version
assert_eq "${RELEASE_TAG}" 'v1.106.4-r2' 'linux: explicit maintenance tag stays pinned'
assert_eq "${OFFICIAL_VERSION}" '1.106.4' 'linux: explicit tag base version'

# Release metadata must be requested for the full maintenance tag.
mkdir -p "${work}/bin"
cat >"${work}/bin/curl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${CURL_LOG}"
printf '%s\n' "${CURL_RESPONSE:-}"
EOF
chmod +x "${work}/bin/curl"
CURL_LOG="${work}/curl.log"
: >"${CURL_LOG}"
CURL_HTTP1_FLAG='' REPO='LiuTangLei/tailscale' RELEASE_TAG='v1.106.4-r2' \
	PATH="${work}/bin:${PATH}" CURL_LOG="${CURL_LOG}" \
	fetch_release_metadata >/dev/null
grep -Fq '/releases/tags/v1.106.4-r2' "${CURL_LOG}" || fail 'linux: digest metadata did not use the maintenance tag'

# macOS uses the same selection helpers and exact metadata tag.
load_helpers "${repo}/install-macos.sh" \
	version_parts maintenance_number tag_is_newer_than version_at_least \
	select_highest_version_tag extract_release_tags_by_prerelease \
	release_asset_sha256 fetch_api_url fetch_release_metadata official_version_from_tag

assert_eq "$(official_version_from_tag 'v1.106.4-r2')" '1.106.4' 'macos: explicit maintenance tag base'

run_bash_selection_checks "${repo}/install-macos.sh" 'macos'

CURL_LOG="${work}/curl-macos.log"
: >"${CURL_LOG}"
REPO='LiuTangLei/tailscale' VERSION='v1.106.4-r2' \
	PATH="${work}/bin:${PATH}" CURL_LOG="${CURL_LOG}" \
	fetch_release_metadata >/dev/null
grep -Fq '/releases/tags/v1.106.4-r2' "${CURL_LOG}" || fail 'macos: digest metadata did not use the maintenance tag'

# No network, service operation, package install or execution of staged
# bytes is allowed when either trusted digest is missing or mismatched.
check_stage() (
	local os=$1 entry=$2
	load_helpers "$repo/install-$os.sh" "$entry" release_platform_for_arch \
		release_asset_sha256 verify_release_digest sha256_file has_cmd
	local platform=darwin-arm64 tag=v1.106.4-r2
	[[ $os == macos ]] || platform=linux-arm64
	local REPO=owner/repo RELEASE_TAG=$tag VERSION=$tag MIRROR_PREFIX=https://mirror.invalid
	local TMPDIR=$work TMP_DIRS=() TEMP_DIRS=()
	log() { :; }
	err() { :; }
	info() { :; }
	ok() { :; }
	uname() { echo aarch64; }
	local sample='' hash
	hash=sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
	fetch_release_metadata() { [[ -n $sample ]] && printf '%s' "$sample"; }
	download_file() { echo fetch >>"$work/downloads"; printf abc >"$2"; }
	smart_download() { download_file "$@"; }
	verify_binary() { :; }
	verify_downloaded_binary() { :; }
	binary_version() { touch "$work/executed"; }
	verify_binary_version() { touch "$work/executed"; }
	official_version_from_tag() { echo 1.106.4; }
	local pair edit
	pair=$(jq -nc --arg p "$platform" --arg tag "$tag" --arg h "$hash" \
		'{tag_name:$tag, assets:[{name:("tailscale-"+$p),digest:$h},{name:("tailscaled-"+$p),digest:$h}]}')
	for edit in empty '.tag_name="v1.106.4-r1"' 'del(.assets[1])' 'del(.assets[0].digest)' \
		'.assets[1].digest="sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"'; do
		: >"$work/downloads"
		sample=$(jq -c "$edit" <<<"$pair")
		if "$entry"; then fail "$os accepted unverified asset pair"; fi
		[[ ! -e $work/executed ]] || fail "$os executed unverified bytes"
		if [[ $edit == *aaaaaaaa* ]]; then
			[[ $(wc -l <"$work/downloads") -eq 2 ]] || fail "$os did not reach byte verification"
		else
			[[ ! -s $work/downloads ]] || fail "$os fetched before metadata validation"
		fi
	done
	echo "PASS: $os rejects unavailable metadata, wrong revisions and mixed CLI/daemon pairs before execution"
)
check_stage linux stage_release_binaries
check_stage macos install_binaries

echo 'All release selection and maintenance pinning checks passed.'
