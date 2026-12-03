ifndef MOD_PUBNIX_BASE
MOD_PUBNIX_BASE := 1

# The goal is the machine. Exporting it here means the very first
# commissioning run -- before pubnix.env is stowed into ~/.config/env --
# already behaves rootless, and every recipe below sees the identity.
export MACHINE_TYPE := pubnix

PUBNIX_BASE_MODULES := base pkit crontab wireproxy
$(foreach d,$(PUBNIX_BASE_MODULES),$(call include-module,$d))

.PHONY: pubnix-base
pubnix-base: sys-pkgs $(PUBNIX_BASE_MODULES)
	@$(stow-module)
	echo "✓ Pubnix base profile applied successfully."
	@$(mark-applied)
endif
