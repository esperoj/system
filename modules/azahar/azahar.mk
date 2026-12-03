ifndef MOD_AZAHAR
MOD_AZAHAR := 1

# The 3DS emulator (Citra/Lime3DS successor). No Debian package; the
# release ships one unversioned Linux AppImage per tag — no arch in the
# name — and the tag inside the resolved URL is the release identity
# install-tool compares on --update. On-demand on the desktop,
# deliberately not part of the desktop profile.
#
# That one AppImage is an x86_64 build (the upstream Linux job is
# linux-x86_64); on an arm host the unversioned name would install a
# binary the kernel cannot run, so refuse before downloading.
DEBIAN_PKGS += libfuse2t64

.PHONY: azahar azahar-update
azahar: sys-pkgs
	@if [ "$$(uname -m)" != "x86_64" ]; then echo "azahar: upstream ships only an x86_64 Linux AppImage (this host: $$(uname -m))" >&2; exit 1; fi
	@install-tool azahar gh:azahar-emu/azahar 'azahar\.AppImage$$'
	@$(mark-applied)

azahar-update: azahar
	@if [ "$$(uname -m)" != "x86_64" ]; then echo "azahar: upstream ships only an x86_64 Linux AppImage (this host: $$(uname -m))" >&2; exit 1; fi
	@install-tool --update azahar gh:azahar-emu/azahar 'azahar\.AppImage$$'
endif
