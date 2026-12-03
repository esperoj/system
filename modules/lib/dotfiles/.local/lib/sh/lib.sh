#!/bin/sh
# lib.sh - the system's single shared shell library.
# Resolved through the two-location contract: $LIB_DIR (set by Make or
# bootstrap, pointing at the repo) or ~/.local/lib (installed, standalone).
# Sections: OS engine (exports OS DISTRO ARCH XARCH UARCH), machine engine
# (resolves MACHINE_TYPE and NODE_NAME: explicit environment first, then
# ~/.config/env/*.env) and fetch engine (URL resolution with placeholder
# substitution, archive naming, release identity, download, extraction —
# used by fetch-bin and install-tool).
set -eu

# --- OS engine ---------------------------------------------------------
_uname_s=$(uname -s)
_uname_m=$(uname -m)

case "$_uname_s" in
Linux)
	# TERMUX_ROOT overrides the mount point only so a test (or a chroot)
	# can hide the host's /data/data/com.termux; production leaves it unset.
	# termux-info counts only when it runs: a PATH mock that answers
	# nonzero means "this is not Termux", which lets the suite pin a
	# plain Linux host even when it is itself running under Termux.
	if [ -d "${TERMUX_ROOT:-/data/data/com.termux}" ] ||
		{ command -v termux-info >/dev/null 2>&1 && termux-info >/dev/null 2>&1; }; then
		OS="android"
		DISTRO="termux"
	elif [ -f /etc/alpine-release ]; then
		OS="linux"
		DISTRO="alpine"
	elif [ -f /etc/debian_version ]; then
		OS="linux"
		DISTRO="debian"
	else
		OS="linux"
		DISTRO="unknown"
	fi
	;;
FreeBSD)
	OS="freebsd"
	DISTRO="freebsd"
	;;
*)
	OS="unknown"
	DISTRO="unknown"
	;;
esac

# ARCH: Go/Debian-style names. XARCH: the vendor style some release
# archives use instead (7zip names amd64 "x64"). UARCH: the uname style a
# few upstreams name assets with instead (ppsspp, shellcheck: x86_64).
UARCH="$_uname_m"
case "$_uname_m" in
x86_64) ARCH="amd64" XARCH="x64" ;;
aarch64 | arm64) ARCH="arm64" XARCH="arm64" ;;
armv7l) ARCH="armhf" XARCH="arm" ;;
i386 | i686) ARCH="386" XARCH="386" ;;
*) ARCH="$_uname_m" XARCH="$_uname_m" ;;
esac

export OS DISTRO ARCH XARCH UARCH
unset _uname_s _uname_m

# --- Machine engine ----------------------------------------------------
# MACHINE_TYPE names the node's role (termux, desktop, pubnix,
# container); NODE_NAME names the node itself — the label restic hosts
# snapshots under, notify and sync stamp their messages with, and the
# profile env files default to the machine type. Two nodes of one type
# (two phones, two pubnixes) share a MACHINE_TYPE, never a NODE_NAME.
# Precedence, stated once:
#   1. an explicit environment value always wins (make goals export it,
#      CI and `docker run -e` set it, an ad-hoc shell can override it);
#   2. otherwise the installed env files (~/.config/env/*.env — the same
#      files .profile exports at login) supply it, so non-login contexts
#      (make recipes, cron, one-shot ssh) see the identity too. The
#      files assign through ${VAR:-default}, so a node-local override
#      file can set NODE_NAME before the profile's file is sourced
#      (.profile sources the whole directory) — that is how a second
#      phone keeps its own name while both stay MACHINE_TYPE=termux;
#   3. otherwise MACHINE_TYPE exports empty and the node stays unnamed;
#      NODE_NAME falls back to uname -n — the honest host name, so a
#      hostname consumer never labels a node "localhost" except by the
#      host's own doing on an uncommissioned shell.
# Each variable is resolved independently: a make recipe exporting only
# MACHINE_TYPE still picks NODE_NAME up from the env files. Files are
# sourced but not re-exported: only MACHINE_TYPE and NODE_NAME leave
# this section, so no other login-time variable leaks into installers.
if [ -z "${MACHINE_TYPE:-}" ] && [ -d "$HOME/.config/env" ]; then
	for _env in "$HOME"/.config/env/*.env; do
		[ -f "$_env" ] || continue
		# shellcheck source=/dev/null
		. "$_env"
	done
fi
# NODE_NAME resolves on its own, never at MACHINE_TYPE's expense: when
# the type is already explicit (a make recipe exported it), the files
# are read inside a subshell and only the node name crosses back — an
# env file with a plain MACHINE_TYPE=... assignment cannot clobber the
# explicit value, whatever the file format.
if [ -z "${NODE_NAME:-}" ] && [ -d "$HOME/.config/env" ]; then
	NODE_NAME=$(
		for _env in "$HOME"/.config/env/*.env; do
			[ -f "$_env" ] || continue
			# shellcheck source=/dev/null
			. "$_env"
		done
		printf '%s' "${NODE_NAME:-}"
	)
fi
export MACHINE_TYPE="${MACHINE_TYPE:-}"
export NODE_NAME="${NODE_NAME:-$(uname -n)}"
unset _env

# --- Fetch engine ------------------------------------------------------
# Public surface: fetch_resolve_url (source -> concrete URL, placeholders
# substituted), fetch_url_name (URL -> the archive name actually served),
# fetch_release_id (URL -> its canonical identity for change detection),
# fetch_download, fetch_extract. _-prefixed helpers are internal.

# Substitute {OS} {ARCH} {XARCH} {UARCH} placeholders with the OS engine's
# values. {OS} maps android to linux: upstream archives never publish
# "android" assets, and their static linux builds are what run under
# Termux.
_fetch_subst() {
	_sub_os=$OS
	case "$OS" in
	android) _sub_os=linux ;;
	esac
	printf '%s' "$1" | sed -e "s|{OS}|$_sub_os|g" -e "s|{ARCH}|$ARCH|g" -e "s|{XARCH}|$XARCH|g" -e "s|{UARCH}|$UARCH|g"
}

# The URL the redirect chain ends at (empty when the probe fails). The
# probe follows the whole chain — a single hop is not enough on
# multi-hop CDNs — and is what names the real asset behind generic
# "latest" links and what gives a release its identity.
_fetch_effective_url() {
	curl -fsSIL -o /dev/null -w '%{url_effective}' "$1" 2>/dev/null || true
}

# Does this basename name an archive fetch_extract handles?
_fetch_is_archive() {
	case "$1" in
	*.tar | *.tar.gz | *.tgz | *.tar.xz | *.tar.zst | *.tar.bz2 | *.zip | *.bz2 | *.gz) return 0 ;;
	*) return 1 ;;
	esac
}

# The archive name a URL serves: the requested basename when it already
# looks like an archive, else the one the redirect chain ends at — a
# generic name ("latest" from dl.filippo.io) hides the real asset behind
# a redirect. The chain's final URL may still hide the name from its
# path: Azure/GCS-backed release CDNs (dl.filippo.io's "latest" link
# ends at one) put an opaque asset ID in the path and carry the real
# name in a Content-Disposition style query parameter — filename=...,
# URL-encoded as filename%3D... inside rscd / response-content-
# disposition — so the query is searched too before giving up.
fetch_url_name() {
	_name=$(basename "${1%%\?*}")
	if ! _fetch_is_archive "$_name"; then
		_effective=$(_fetch_effective_url "$1")
		_candidate=$(printf '%s\n' "$_effective" | sed 's/[?#].*$//')
		_candidate=${_candidate##*/}
		if ! _fetch_is_archive "$_candidate"; then
			# Azure/GCS-backed release CDNs put an opaque asset
			# ID in the path and carry the real name in a
			# Content-Disposition style query parameter:
			# filename=..., URL-encoded as filename%3D...
			# inside rscd / response-content-disposition. The
			# encoded form is tried first (that is what those
			# CDNs emit); the plain form covers servers that
			# leave the value unencoded.
			_candidate=$(printf '%s\n' "$_effective" |
				sed -n 's/.*filename%3[dD]\([^&; ]*\).*/\1/p')
			if [ -z "$_candidate" ]; then
				_candidate=$(printf '%s\n' "$_effective" |
					sed -n 's/.*filename=\([^&; ]*\).*/\1/p')
			fi
		fi
		if _fetch_is_archive "$_candidate"; then
			_name=$_candidate
		fi
	fi
	printf '%s\n' "$_name"
}

# --- GitHub release resolution -----------------------------------------
# Two asset strategies tried in order, each printing the asset URL or
# nothing and never failing the pipeline (a curl error reads as
# "strategy unavailable"): the REST API first, then the releases page's
# expanded_assets fragment, which bypasses API rate limits. The tag the
# /releases/latest redirect names serves both the fragment fallback and
# the patternless source tarball.

# The latest release's tag, via the /releases/latest redirect. Empty
# when the redirect does not name a tag (no releases published).
_gh_latest_tag() {
	_fetch_effective_url "https://github.com/$1/releases/latest" | sed -n 's|.*/tag/||p'
}

# 1. The GitHub REST API (authenticated or unauthenticated).
_gh_api() {
	_gh_repo=$1
	_gh_pat=$2
	_gh_url=""
	set -- -fsSL -H "User-Agent: fetch-bin" -H "Accept: application/vnd.github+json"
	[ -n "${GITHUB_TOKEN:-}" ] && set -- "$@" -H "Authorization: Bearer ${GITHUB_TOKEN}"
	_gh_json=$(curl "$@" "https://api.github.com/repos/${_gh_repo}/releases/latest" 2>/dev/null) || _gh_json=""
	if [ -n "$_gh_json" ]; then
		# jq when available, else POSIX sed (breaks the chicken-and-egg
		# dependency of fetching jq with jq)
		if command -v jq >/dev/null 2>&1; then
			_gh_url=$(printf '%s\n' "$_gh_json" | jq -r '.assets[].browser_download_url // empty' 2>/dev/null | grep -E "$_gh_pat" | head -n 1 || true)
		fi
		if [ -z "$_gh_url" ]; then
			_gh_url=$(printf '%s\n' "$_gh_json" | sed -n 's/.*"browser_download_url":[[:space:]]*"\([^"]*\)".*/\1/p' | grep -E "$_gh_pat" | head -n 1 || true)
		fi
	fi
	printf '%s\n' "$_gh_url"
}

# 2. The expanded_assets fragment of the releases page — no API rate
#    limit. The fragment path rides in the page's HTML, or is derived
#    from the tag the /releases/latest redirect names.
_gh_assets_page() {
	_gh_repo=$1
	_gh_pat=$2
	_gh_url=""
	_gh_assets=""
	_gh_path=$(curl -fsSL "https://github.com/${_gh_repo}/releases/latest" 2>/dev/null | grep -oE '[^"]*expanded_assets/[^"]+' | head -n 1 || true)
	if [ -z "$_gh_path" ]; then
		_gh_tag=$(_gh_latest_tag "$_gh_repo")
		[ -n "$_gh_tag" ] && _gh_path="${_gh_repo}/releases/expanded_assets/${_gh_tag}"
	fi
	case "$_gh_path" in
	http://* | https://*) _gh_assets=$_gh_path ;;
	/*) _gh_assets="https://github.com$_gh_path" ;;
	?*) _gh_assets="https://github.com/$_gh_path" ;;
	esac
	if [ -n "$_gh_assets" ]; then
		_gh_html=$(curl -fsSL "$_gh_assets" 2>/dev/null) || _gh_html=""
		_gh_url=$(printf '%s\n' "$_gh_html" | grep -oE 'href="[^"]*/releases/download/[^"]+"' | sed -e 's/^href="//' -e 's/"$//' -e 's/[?#].*//' | grep -E "$_gh_pat" | head -n 1 || true)
		case "$_gh_url" in
		/*) _gh_url="https://github.com${_gh_url}" ;;
		esac
	fi
	printf '%s\n' "$_gh_url"
}

# Resolve a source to a concrete download URL. Sources: direct http(s)
# URLs (passthrough), GitHub repos via "gh:owner/repo" [asset-regex]
# (the two strategies above; without a regex, the latest release's
# source tarball). Placeholders are substituted first, so callers write
# patterns in terms of the machine, never the asset naming at hand.
fetch_resolve_url() {
	_source=$(_fetch_subst "$1")
	_pattern=$(_fetch_subst "${2:-}")
	case "$_source" in
	http://* | https://*)
		echo "$_source"
		;;
	gh:*)
		_repo="${_source#gh:}"
		if [ -n "$_pattern" ]; then
			_url=$(_gh_api "$_repo" "$_pattern")
			if [ -z "$_url" ]; then
				_url=$(_gh_assets_page "$_repo" "$_pattern")
			fi
			if [ -z "$_url" ]; then
				echo "fetch: Asset matching '$_pattern' not found for ${_repo}" >&2
				return 1
			fi
			echo "$_url"
		else
			_tag=$(_gh_latest_tag "$_repo")
			if [ -z "$_tag" ]; then
				echo "fetch: Failed to resolve latest tag for ${_repo}" >&2
				return 1
			fi
			echo "https://github.com/${_repo}/archive/refs/tags/${_tag}.tar.gz"
		fi
		;;
	*)
		echo "fetch: Unsupported source scheme '$_source'" >&2
		return 1
		;;
	esac
}

# Download URL to a specific file
fetch_download() {
	_url="$1"
	_output="$2"
	mkdir -p "$(dirname "$_output")"
	curl -fsSL -o "$_output" "$_url"
}

# Portable extraction into a destination directory. tar auto-detects its
# compression on every modern platform (GNU, BSD/libarchive, busybox),
# so one arm covers every compressed tarball; the single-file
# compressors and the raw-executable fallback stay explicit.
fetch_extract() {
	_archive="$1"
	_dest="$2"
	mkdir -p "$_dest"
	case "$_archive" in
	*.tar | *.tar.gz | *.tgz | *.tar.xz | *.tar.zst | *.tar.bz2)
		tar -xf "$_archive" -C "$_dest"
		;;
	*.zip)
		unzip -q -o "$_archive" -d "$_dest"
		;;
	*.bz2)
		_name=$(basename "$_archive" .bz2)
		bunzip2 -c "$_archive" >"$_dest/$_name"
		;;
	*.gz)
		_name=$(basename "$_archive" .gz)
		gunzip -c "$_archive" >"$_dest/$_name"
		;;
	*)
		# Raw uncompressed executable
		_name=$(basename "$_archive")
		cp "$_archive" "$_dest/$_name"
		;;
	esac
}

# The canonical identity of a resolved release URL, for change
# detection: a versioned github.com/.../releases/download/ URL is its
# own identity (the tag rides in the path, so "already latest" is a
# zero-probe string comparison); a direct "latest" link resolves to the
# same URL on every run, so its identity is the concrete asset the
# redirect chain ends at — signed query strings differ per request and
# are dropped.
fetch_release_id() {
	case "$1" in
	*github.com/*/releases/download/*) printf '%s\n' "$1" ;;
	*) _fetch_effective_url "$1" | sed 's/[?#].*$//' ;;
	esac
}
