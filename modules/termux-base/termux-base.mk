ifndef MOD_TERMUX_BASE
MOD_TERMUX_BASE := 1

# Machine identity for recipes: the goal is the machine (see pubnix.mk).
# Termux is the canonical profile; `phone` is kept as an alias for it.
export MACHINE_TYPE := termux

TERMUX_BASE_MODULES := base restic
$(foreach d,$(TERMUX_BASE_MODULES),$(call include-module,$d))

.PHONY: termux-base termux-base-pre
termux-base: sys-pkgs $(TERMUX_BASE_MODULES) .WAIT termux-base-pre
	@$(stow-module)
	echo "✓ Termux base profile applied successfully."
	@$(mark-applied)

.PHONY: termux-base-pre
termux-base-pre:
	@echo "deb https://packages-cf.termux.dev/apt/termux-main stable main" > "$${PREFIX}/etc/apt/sources.list"
endif
