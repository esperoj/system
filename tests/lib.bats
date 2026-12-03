# lib.sh — the engines: OS/arch/machine resolution and the offline parts
# of the fetch engine. The environment the library reads is fully mocked
# (uname through a PATH file, env files through the sandbox HOME, curl
# through PATH mocks), so these tests hold on every host that can run
# bats.

load 'test_helper'

LIB="$REPO_ROOT/modules/lib/dotfiles/.local/lib/sh/lib.sh"

@test "OS engine: linux x86_64 maps to the three arch naming styles" {
	mocks
	mock_uname Linux x86_64
	run sh -c '. "$1"; printf "%s %s %s %s\n" "$OS" "$ARCH" "$XARCH" "$UARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "linux amd64 x64 x86_64" ]
}

@test "OS engine: aarch64 is Go arm64, vendor arm64, uname aarch64" {
	mocks
	mock_uname Linux aarch64
	run sh -c '. "$1"; printf "%s %s %s %s\n" "$OS" "$ARCH" "$XARCH" "$UARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "linux arm64 arm64 aarch64" ]
}

@test "OS engine: armv7l is Go armhf, vendor arm, uname armv7l" {
	mocks
	mock_uname Linux armv7l
	run sh -c '. "$1"; printf "%s %s %s %s\n" "$OS" "$ARCH" "$XARCH" "$UARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "linux armhf arm armv7l" ]
}

@test "OS engine: FreeBSD is its own OS and distro" {
	mocks
	mock_uname FreeBSD x86_64
	run sh -c '. "$1"; printf "%s %s %s %s\n" "$OS" "$DISTRO" "$ARCH" "$UARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "freebsd freebsd amd64 x86_64" ]
}

@test "OS engine: an unknown kernel is honest about it, arch untouched" {
	mocks
	mock_uname SunOS x86_64
	run sh -c '. "$1"; printf "%s %s %s\n" "$OS" "$DISTRO" "$UARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "unknown unknown x86_64" ]
}

@test "OS engine: the termux marker makes Linux read as android/termux" {
	mocks
	mock_uname Linux aarch64
	mock_termux
	run sh -c '. "$1"; printf "%s %s %s\n" "$OS" "$DISTRO" "$ARCH"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "android termux arm64" ]
}

@test "machine engine: an explicit MACHINE_TYPE wins over env files" {
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'MACHINE_TYPE=from-file\n' >"$HOME/.config/env/machine.env"
	run env MACHINE_TYPE=explicit sh -c '. "$1"; printf "%s\n" "$MACHINE_TYPE"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "explicit" ]
}

@test "machine engine: env files supply the identity otherwise" {
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'MACHINE_TYPE=from-file\n' >"$HOME/.config/env/machine.env"
	run sh -c '. "$1"; printf "%s\n" "$MACHINE_TYPE"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "from-file" ]
}

@test "machine engine: nothing supplies it, and it says so (empty)" {
	sandbox
	run sh -c '. "$1"; printf "%s\n" "${MACHINE_TYPE:-unset}"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "unset" ]
}

@test "node engine: env files supply NODE_NAME beside MACHINE_TYPE" {
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'MACHINE_TYPE="${MACHINE_TYPE:-termux}"\nNODE_NAME="${NODE_NAME:-termux}"\n' \
		>"$HOME/.config/env/termux.env"
	run sh -c '. "$1"; printf "%s %s\n" "$MACHINE_TYPE" "$NODE_NAME"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "termux termux" ]
}

@test "node engine: the env file default yields to a preset NODE_NAME" {
	# The ${NODE_NAME:-...} shape is the per-node override contract: a
	# node-local file (or docker run -e) sets the name before the
	# profile's file is sourced, and the profile keeps it.
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'NODE_NAME="${NODE_NAME:-termux}"\n' >"$HOME/.config/env/termux.env"
	run sh -c 'NODE_NAME=squire; . "$1"; printf "%s\n" "$NODE_NAME"' sh "$HOME/.config/env/termux.env"
	[ "$status" -eq 0 ]
	[ "$output" = "squire" ]
	run sh -c '. "$1"; printf "%s\n" "$NODE_NAME"' sh "$HOME/.config/env/termux.env"
	[ "$status" -eq 0 ]
	[ "$output" = "termux" ]
}

@test "node engine: an explicit NODE_NAME wins over env files" {
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'NODE_NAME="${NODE_NAME:-termux}"\n' >"$HOME/.config/env/termux.env"
	run env NODE_NAME=explicit sh -c '. "$1"; printf "%s\n" "$NODE_NAME"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "explicit" ]
}

@test "node engine: NODE_NAME resolves independently of MACHINE_TYPE" {
	# A make recipe exporting only MACHINE_TYPE still picks the node
	# name up from the env files (the two loops in the machine engine).
	sandbox
	mkdir -p "$HOME/.config/env"
	printf 'MACHINE_TYPE="${MACHINE_TYPE:-termux}"\nNODE_NAME="${NODE_NAME:-squire}"\n' \
		>"$HOME/.config/env/termux.env"
	run env MACHINE_TYPE=explicit sh -c '. "$1"; printf "%s %s\n" "$MACHINE_TYPE" "$NODE_NAME"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "explicit squire" ]
}

@test "node engine: nothing supplies it, and uname -n is the fallback" {
	sandbox
	run sh -c '. "$1"; printf "%s\n" "$NODE_NAME"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "$(uname -n)" ]
}

@test "fetch engine: direct https URLs pass through untouched" {
	run sh -c '. "$1"; fetch_resolve_url "https://example.com/some/asset.tar.gz"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "https://example.com/some/asset.tar.gz" ]
}

@test "fetch engine: placeholders are substituted from the OS engine" {
	mocks
	mock_uname Linux x86_64
	run sh -c '. "$1"; fetch_resolve_url "https://example.com/dl/tool-{OS}-{ARCH}.tar.gz"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "https://example.com/dl/tool-linux-amd64.tar.gz" ]
}

@test "fetch engine: {OS} maps android to linux, the asset naming" {
	mocks
	mock_uname Linux aarch64
	mock_termux
	run sh -c '. "$1"; fetch_resolve_url "https://example.com/dl/tool-{OS}-{UARCH}.tar.gz"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "https://example.com/dl/tool-linux-aarch64.tar.gz" ]
}

@test "fetch engine: unsupported schemes fail loudly" {
	run sh -c '. "$1"; fetch_resolve_url "ftp://nope.invalid/x"' sh "$LIB"
	[ "$status" -ne 0 ]
	case "$output" in
	*"Unsupported source scheme"*) ;;
	*) return 1 ;;
	esac
}

@test "fetch engine: an archive-looking basename names itself, no probe" {
	mocks
	# curl must not run: no mock answers it, and none is needed
	printf '#!/bin/sh\necho "fetch engine test: curl must not run" >&2\nexit 1\n' >"$MOCKS/curl"
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_url_name "https://example.com/some/tool-v1.2.3.tar.gz"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "tool-v1.2.3.tar.gz" ]
}

@test "fetch engine: a generic name resolves through the redirect chain" {
	mocks
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: answer the following probe with the final asset URL
followed=0 fmt=
while [ $# -gt 0 ]; do
	case "$1" in
	-fsSIL) followed=1 ;;
	-w) fmt=$2; shift ;;
	esac
	shift
done
if [ -n "$fmt" ]; then
	[ "$followed" -eq 1 ] && printf 'https://cdn.example.com/mytool-v2.0.0.tar.gz\n'
fi
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_url_name "https://example.com/latest?for=linux/amd64"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "mytool-v2.0.0.tar.gz" ]
}

@test "fetch engine: a query filename behind a generic link names the asset" {
	mocks
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: dl.filippo.io's "latest" chain ends at an Azure-backed
# signed URL: an opaque asset ID in the path, the real name in the
# query's Content-Disposition parameters (rscd / response-content-
# disposition), URL-encoded as filename%3D...
while [ $# -gt 0 ]; do
	case "$1" in
		-w) printf 'https://release-assets.example.com/asset/28294fe9-2547-498c-8b18-b8b2f4354007?sp=r&se=2026-01-01&rscd=attachment%%3B+filename%%3Dage-v1.4.0-linux-amd64.tar.gz&response-content-disposition=attachment%%3B+filename%%3Dage-v1.4.0-linux-amd64.tar.gz\n'; exit 0 ;;
	esac
	shift
done
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_url_name "https://dl.filippo.io/age/latest?for=linux/amd64"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "age-v1.4.0-linux-amd64.tar.gz" ]
}

@test "fetch engine: an unencoded query filename names the asset too" {
	mocks
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: the same shape with the value left unencoded
while [ $# -gt 0 ]; do
	case "$1" in
		-w) printf 'https://cdn.example.com/id/0f0f0f0f?content-disposition=attachment;+filename=age-v1.4.0-linux-arm64.tar.gz&x=y\n'; exit 0 ;;
	esac
	shift
done
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_url_name "https://dl.filippo.io/age/latest?for=linux/arm64"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "age-v1.4.0-linux-arm64.tar.gz" ]
}

@test "fetch engine: a CDN query without a filename keeps the generic name" {
	mocks
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: opaque path, query carries no filename parameter at all
while [ $# -gt 0 ]; do
	case "$1" in
		-w) printf 'https://release-assets.example.com/asset/28294fe9-2547-498c-8b18-b8b2f4354007?sig=per-request\n'; exit 0 ;;
	esac
	shift
done
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_url_name "https://example.com/latest"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "latest" ]
}

@test "fetch engine: release identity drops the signed query string" {
	mocks
	cat >"$MOCKS/curl" <<'EOF'
#!/bin/sh
# test mock: the probe lands on a signed URL
while [ $# -gt 0 ]; do
	case "$1" in
	-w) printf 'https://cdn.example.com/age-v1.3.2-linux-amd64.tar.gz?sig=per-request'; exit 0 ;;
	esac
	shift
done
exit 0
EOF
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_release_id "https://dl.example.com/age/latest"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "https://cdn.example.com/age-v1.3.2-linux-amd64.tar.gz" ]
}

@test "fetch engine: a versioned GitHub download URL is its own identity" {
	mocks
	# curl must not run: the tag rides in the path, no probe is spent
	printf '#!/bin/sh\nexit 1\n' >"$MOCKS/curl"
	chmod +x "$MOCKS/curl"
	run sh -c '. "$1"; fetch_release_id "https://github.com/jqlang/jq/releases/download/jq-1.8.1/jq-linux-amd64"' sh "$LIB"
	[ "$status" -eq 0 ]
	[ "$output" = "https://github.com/jqlang/jq/releases/download/jq-1.8.1/jq-linux-amd64" ]
}

@test "fetch engine: extraction unpacks a tarball" {
	sandbox
	mkdir -p "$HOME/src/pkg"
	printf 'payload\n' >"$HOME/src/pkg/file.txt"
	tar -czf "$HOME/src/pkg.tar.gz" -C "$HOME/src" pkg
	mkdir -p "$HOME/out"
	run sh -c '. "$1"; fetch_extract "$2" "$3"' sh "$LIB" "$HOME/src/pkg.tar.gz" "$HOME/out"
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/out/pkg/file.txt")" = "payload" ]
}

@test "fetch engine: extraction unpacks a single gzipped file" {
	sandbox
	printf 'payload2\n' >"$HOME/plain"
	gzip "$HOME/plain"
	mkdir -p "$HOME/out"
	run sh -c '. "$1"; fetch_extract "$2" "$3"' sh "$LIB" "$HOME/plain.gz" "$HOME/out"
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/out/plain")" = "payload2" ]
}
