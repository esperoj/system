ifndef MOD_TERMUX_BASE
MOD_TERMUX_BASE := 1

# Machine identity for recipes: the goal is the machine (see pubnix.mk).
# Termux is the canonical mobile profile.
export MACHINE_TYPE := termux

# The apt mirror termux installs ride is install-sys-pkg's to pin
# (TERMUX_MIRROR: the Asia mirror by default, overridable from the
# environment) — one place, written before the first apt update, so the
# commissioning downloads themselves take it.

TERMUX_BASE_MODULES := base pkit datasette restic
$(foreach d,$(TERMUX_BASE_MODULES),$(call include-module,$d))

.PHONY: termux-base
termux-base: sys-pkgs $(TERMUX_BASE_MODULES)
	@$(stow-module)
	echo "✓ Termux base profile applied successfully."
	@$(mark-applied)
endif
