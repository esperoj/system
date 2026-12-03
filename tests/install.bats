# The installer gates: install-sys-pkg's privilege model and
# install-tool's PATH rule, tested on the paths that stay offline.

load 'test_helper'

@test "install-sys-pkg: pubnix machines skip loudly and exit 0" {
	sandbox
	run env MACHINE_TYPE=pubnix COMMON_PKGS="alpha beta" LIB_DIR="$LIB_DIR" install-sys-pkg
	[ "$status" -eq 0 ]
	case "$output" in
	*"MACHINE_TYPE=pubnix"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"alpha beta"*) ;;
	*) return 1 ;;
	esac
}

@test "install-sys-pkg: the pubnix skip holds under a root shell too" {
	sandbox
	mocks
	# The same contract, pinned on the uid CI runs under: Crow's step
	# containers start as the image's default user (root for the Debian
	# images), GitHub's runners as an unprivileged one -- the skip is the
	# machine's answer, so a root uid must not graduate into apt.
	printf '#!/bin/sh\n[ "$1" = "-u" ] && echo 0\nexit 0\n' >"$MOCKS/id"
	chmod +x "$MOCKS/id"
	run env MACHINE_TYPE=pubnix COMMON_PKGS="alpha beta" LIB_DIR="$LIB_DIR" install-sys-pkg
	[ "$status" -eq 0 ]
	case "$output" in
	*"MACHINE_TYPE=pubnix"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"alpha beta"*) ;;
	*) return 1 ;;
	esac
}

@test "install-sys-pkg: termux pins the mirror before its first apt run" {
	sandbox
	mocks
	mock_termux
	# $MOCKS exists, so lib.sh's OS engine answers Termux.
	export TERMUX_ROOT="$MOCKS"
	export PREFIX="$HOME/prefix"
	mkdir -p "$PREFIX/etc/apt"
	# The mock fails the moment apt runs before the pin: the mirror's
	# whole point is that the commissioning downloads ride it.
	cat >"$MOCKS/apt-get" <<'EOF'
#!/bin/sh
# test mock: apt runs only after the sources.list pin
[ -s "$PREFIX/etc/apt/sources.list" ] || {
	echo "apt-get ran before the mirror pin" >&2
	exit 1
}
echo "apt-get $*"
EOF
	chmod +x "$MOCKS/apt-get"
	export TERMUX_MIRROR=https://mirror.example/termux
	run env LIB_DIR="$LIB_DIR" install-sys-pkg ripgrep
	[ "$status" -eq 0 ]
	[ "$(cat "$PREFIX/etc/apt/sources.list")" = "deb https://mirror.example/termux stable main" ]
}

@test "install-sys-pkg: termux without an override pins the phone's Asia mirror" {
	sandbox
	mocks
	mock_termux
	export TERMUX_ROOT="$MOCKS"
	export PREFIX="$HOME/prefix"
	mkdir -p "$PREFIX/etc/apt"
	printf '#!/bin/sh\necho "apt-get $*"\n' >"$MOCKS/apt-get"
	chmod +x "$MOCKS/apt-get"
	run env -u TERMUX_MIRROR LIB_DIR="$LIB_DIR" install-sys-pkg ripgrep
	[ "$status" -eq 0 ]
	[ "$(cat "$PREFIX/etc/apt/sources.list")" = "deb https://mirrors.nguyenhoang.cloud/termux/termux-main stable main" ]
}

@test "install-sys-pkg: an empty package set is a silent no-op" {
	sandbox
	run env COMMON_PKGS="" DEBIAN_PKGS="" TERMUX_PKGS="" ALPINE_PKGS="" FREEBSD_PKGS="" \
	        LIB_DIR="$LIB_DIR" install-sys-pkg
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}

@test "install-sys-pkg: no library is a loud failure" {
	sandbox
	run env LIB_DIR=/nonexistent install-sys-pkg somepkg
	[ "$status" -ne 0 ]
	case "$output" in
	*"lib.sh not found"*) ;;
	*) return 1 ;;
	esac
}

@test "install-sys-pkg: a missing library is a loud failure, wherever it is sought" {
	sandbox
	run env -u LIB_DIR HOME=/nonexistent-home install-sys-pkg somepkg
	[ "$status" -ne 0 ]
	case "$output" in
	*"lib.sh not found"*) ;;
	*) return 1 ;;
	esac
}

@test "install-tool: usage without arguments" {
	run install-tool
	[ "$status" -ne 0 ]
	case "$output" in
	*"usage"*) ;;
	*) return 1 ;;
	esac
}

@test "install-tool: a tool already on PATH is never fetched" {
	sandbox
	mocks
	printf '#!/bin/sh\nexit 0\n' >"$MOCKS/jq"
	chmod +x "$MOCKS/jq"
	run env LIB_DIR="$LIB_DIR" install-tool jq gh:jqlang/jq 'jq-{OS}-{ARCH}$'
	[ "$status" -eq 0 ]
	case "$output" in
	*"already installed"*) ;;
	*) return 1 ;;
	esac
}

@test "install-tool: --update on a host-provided copy reports, never fetches" {
	sandbox
	mocks
	printf '#!/bin/sh\nexit 0\n' >"$MOCKS/jq"
	chmod +x "$MOCKS/jq"
	run env LIB_DIR="$LIB_DIR" install-tool --update jq gh:jqlang/jq 'jq-{OS}-{ARCH}$'
	[ "$status" -eq 0 ]
	case "$output" in
	*"provided by the host"*) ;;
	*) return 1 ;;
	esac
}

@test "install-tool: no library is a loud failure" {
	sandbox
	run env LIB_DIR=/nonexistent install-tool jq gh:jqlang/jq
	[ "$status" -ne 0 ]
	case "$output" in
	*"lib.sh not found"*) ;;
	*) return 1 ;;
	esac
}

@test "uninstall-tool: usage without arguments" {
	run uninstall-tool
	[ "$status" -ne 0 ]
}

@test "uninstall-tool: removes a fetched tool and its release record" {
	sandbox
	mkdir -p "$HOME/.local/bin" "$HOME/.local/state/system/tools/foo"
	printf '#!/bin/sh\n' >"$HOME/.local/bin/foo"
	printf 'recorded\n' >"$HOME/.local/state/system/tools/foo/url"
	run uninstall-tool foo
	[ "$status" -eq 0 ]
	[ ! -e "$HOME/.local/bin/foo" ]
	[ ! -e "$HOME/.local/state/system/tools/foo" ]
}

@test "uninstall-tool: host-provided copies are reported, never removed" {
	sandbox
	mocks
	printf '#!/bin/sh\nexit 0\n' >"$MOCKS/foo"
	chmod +x "$MOCKS/foo"
	run env PATH="$PATH" uninstall-tool foo
	[ "$status" -eq 0 ]
	case "$output" in
	*"provided by the host"*) ;;
	*) return 1 ;;
	esac
	[ -e "$MOCKS/foo" ]
}

@test "uninstall-tool: an unknown tool is a quiet success" {
	run uninstall-tool nosuchtool
	[ "$status" -eq 0 ]
	case "$output" in
	*"not installed"*) ;;
	*) return 1 ;;
	esac
}

@test "uninstall-tool: no library anywhere is no problem (lib-independence is the feature)" {
	sandbox
	mkdir -p "$HOME/.local/bin"
	printf '#!/bin/sh\n' >"$HOME/.local/bin/foo"
	# no repo lib, no installed lib: the mirror must still work, because
	# it may run after the lib module itself has been unstowed
	run env LIB_DIR=/nonexistent HOME="$HOME" uninstall-tool foo
	[ "$status" -eq 0 ]
	[ ! -e "$HOME/.local/bin/foo" ]
}

@test "fetch-bin: usage without arguments" {
	run fetch-bin
	[ "$status" -ne 0 ]
	case "$output" in
	*"Usage"*) ;;
	*) return 1 ;;
	esac
}

@test "fetch-bin: no library is a loud failure" {
	sandbox
	run env LIB_DIR=/nonexistent fetch-bin "https://example.com/x"
	[ "$status" -ne 0 ]
	case "$output" in
	*"lib.sh not found"*) ;;
	*) return 1 ;;
	esac
}

@test "fetch-bin: names the archive after a multi-hop redirect before installing" {
	sandbox
	mocks
	# A real tarball with one executable, served by the curl mock; the
	# mock answers the archive-naming probe only when it follows the
	# whole chain (-fsSIL), never for a single-hop HEAD.
	mkdir -p "$HOME/src/mytool"
	printf '#!/bin/sh\necho mytool\n' >"$HOME/src/mytool/mytool"
	chmod 755 "$HOME/src/mytool/mytool"
	tar -czf "$HOME/src/mytool.tar.gz" -C "$HOME/src" mytool
	export TARBALL="$HOME/src/mytool.tar.gz"
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: downloads copy the fixed tarball; the redirect probe is
# answered with the final URL only when curl follows the whole chain.
followed=0 out= fmt=
while [ $# -gt 0 ]; do
	case "$1" in
	-fsSIL) followed=1 ;;
	-w) fmt=$2; shift ;;
	-o) out=$2; shift ;;
	esac
	shift
done
if [ -n "$fmt" ]; then
	if [ "$followed" -eq 1 ]; then
		printf 'https://cdn.example.com/mytool-v2.0.0.tar.gz\n'
	fi
	exit 0
fi
if [ -n "$out" ] && [ "$out" != /dev/null ]; then
	cp "$TARBALL" "$out"
fi
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run env LIB_DIR="$LIB_DIR" fetch-bin "https://example.com/latest" "" mytool
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/.local/bin/mytool")" = '#!/bin/sh
echo mytool' ]
	[ -x "$HOME/.local/bin/mytool" ]
}

@test "install-tool: fetches through the gate and records the release identity" {
	sandbox
	mocks
	mock_uname Linux x86_64
	# A real tarball with one executable, served by the curl mock: the
	# GitHub API answers with one linux-amd64 asset; downloads copy the
	# fixed tarball. Covers both parsers: jq where installed, sed elsewhere.
	mkdir -p "$HOME/src/mytool"
	printf '#!/bin/sh\necho mytool\n' >"$HOME/src/mytool/mytool"
	chmod 755 "$HOME/src/mytool/mytool"
	tar -czf "$HOME/src/mytool.tar.gz" -C "$HOME/src" mytool
	export TARBALL="$HOME/src/mytool.tar.gz"
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: the GitHub API answers with one asset; downloads copy the
# fixed tarball
case "$*" in
*api.github.com*)
	printf '{"assets":[{"browser_download_url":"https://github.com/acme/mytool/releases/download/v2.0.0/mytool-v2.0.0-linux-amd64.tar.gz"}]}'
	exit 0
	;;
esac
out=
while [ $# -gt 0 ]; do
	case "$1" in
	-o) out=$2; shift ;;
	esac
	shift
done
if [ -n "$out" ] && [ "$out" != /dev/null ]; then
	cp "$TARBALL" "$out"
fi
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run env LIB_DIR="$LIB_DIR" install-tool mytool gh:acme/mytool 'mytool-.*-{OS}-{ARCH}\.tar\.gz$'
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/.local/bin/mytool")" = '#!/bin/sh
echo mytool' ]
	[ -x "$HOME/.local/bin/mytool" ]
	[ "$(cat "$HOME/.local/state/system/tools/mytool/url")" = "https://github.com/acme/mytool/releases/download/v2.0.0/mytool-v2.0.0-linux-amd64.tar.gz" ]
}

@test "install-tool: --update with an unchanged release is a no-download skip" {
	sandbox
	mocks
	mock_uname Linux x86_64
	mkdir -p "$HOME/src/mytool"
	printf '#!/bin/sh\necho mytool\n' >"$HOME/src/mytool/mytool"
	chmod 755 "$HOME/src/mytool/mytool"
	tar -czf "$HOME/src/mytool.tar.gz" -C "$HOME/src" mytool
	export TARBALL="$HOME/src/mytool.tar.gz"
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: the GitHub API answers with one asset; downloads copy the
# fixed tarball
case "$*" in
*api.github.com*)
	printf '{"assets":[{"browser_download_url":"https://github.com/acme/mytool/releases/download/v2.0.0/mytool-v2.0.0-linux-amd64.tar.gz"}]}'
	exit 0
	;;
esac
out=
while [ $# -gt 0 ]; do
	case "$1" in
	-o) out=$2; shift ;;
	esac
	shift
done
if [ -n "$out" ] && [ "$out" != /dev/null ]; then
	cp "$TARBALL" "$out"
fi
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run env LIB_DIR="$LIB_DIR" install-tool mytool gh:acme/mytool 'mytool-.*-{OS}-{ARCH}\.tar\.gz$'
	[ "$status" -eq 0 ]
	# The tarball disappears: a re-download would fail loudly, so only the
	# identity comparison may answer the second run.
	rm -f "$TARBALL"
	run env LIB_DIR="$LIB_DIR" install-tool --update mytool gh:acme/mytool 'mytool-.*-{OS}-{ARCH}\.tar\.gz$'
	[ "$status" -eq 0 ]
	case "$output" in
	*"already latest"*) ;;
	*) return 1 ;;
	esac
}
