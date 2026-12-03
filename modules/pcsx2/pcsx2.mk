ifndef MOD_PCSX2
MOD_PCSX2 := 1

# The PS2 emulator. Debian carries no pcsx2 package at all, so this is
# fetch-only: the upstream Qt AppImage, a self-contained executable
# fetch-bin installs as-is. AppImages mount themselves through FUSE,
# hence libfuse2t64. On-demand on the desktop, deliberately not part of
# the desktop profile.
#
# Upstream publishes x64 Linux AppImages only (there is no arm64 asset),
# so an arm host would otherwise resolve a pattern that cannot match and
# fail with a confusing "asset not found". Fail with the reason instead.
DEBIAN_PKGS += libfuse2t64

.PHONY: pcsx2 pcsx2-update
pcsx2: sys-pkgs
	@if [ "$$(uname -m)" != "x86_64" ]; then echo "pcsx2: upstream ships only x86_64 Linux AppImages (this host: $$(uname -m))" >&2; exit 1; fi
	@install-tool pcsx2 gh:PCSX2/pcsx2 'pcsx2-v[0-9.]*\.{OS}-appimage-{XARCH}-Qt\.AppImage$$'
	@$(mark-applied)

pcsx2-update: pcsx2
	@if [ "$$(uname -m)" != "x86_64" ]; then echo "pcsx2: upstream ships only x86_64 Linux AppImages (this host: $$(uname -m))" >&2; exit 1; fi
	@install-tool --update pcsx2 gh:PCSX2/pcsx2 'pcsx2-v[0-9.]*\.{OS}-appimage-{XARCH}-Qt\.AppImage$$'
endif
