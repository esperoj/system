ifndef MOD_TERMUX_DEV
MOD_TERMUX_DEV := 1

# The dev phone: the base Termux profile plus the CLI toolchain. GUI
# tools belong to the desktop profile, never here.
TERMUX_DEV_MODULES := termux-base dev
$(foreach d,$(TERMUX_DEV_MODULES),$(call include-module,$d))

.PHONY: termux-dev
termux-dev: sys-pkgs $(TERMUX_DEV_MODULES)
	@$(mark-applied)
endif
