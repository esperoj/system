ifndef MOD_PUBNIX
MOD_PUBNIX := 1

# Backwards-compatible alias: the old pubnix profile included the dev
# toolchain, so it now resolves to pubnix-dev. Use pubnix-base for the
# rootless essentials alone.
$(call include-module,pubnix-dev)

.PHONY: pubnix pubnix-uninstall
pubnix: pubnix-dev

pubnix-uninstall: pubnix-dev-uninstall
endif
