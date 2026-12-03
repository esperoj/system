ifndef MOD_PUBNIX_DEV
MOD_PUBNIX_DEV := 1

# The dev pubnix: the rootless base profile plus the CLI toolchain.
# GUI tools belong to the desktop profile, never here.
PUBNIX_DEV_MODULES := pubnix-base dev
$(foreach d,$(PUBNIX_DEV_MODULES),$(call include-module,$d))

.PHONY: pubnix-dev
pubnix-dev: sys-pkgs $(PUBNIX_DEV_MODULES)
	@$(mark-applied)
endif
