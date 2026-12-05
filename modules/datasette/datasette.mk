ifndef MOD_DATASETTE
MOD_DATASETTE := 1

# The record GUI's other half. Upstream pkit owns no datasette any
# more: `pkit meta gui` is a PATH launcher that runs whichever datasette
# it finds, the gui extra and its lock are gone, so the browser half of
# the GUI is this module's to install -- one pipx venv holding
# datasette beside pkit's zero-dep one, no shared state (the shape the
# old pkit-gui inject could never have: a forced `pipx install --force`
# on pkit's venv recreated it pin by pin and cost minutes for nothing).
# Carried by the profiles that carried pkit-gui (termux-base, desktop)
# and refusing the display-less machine types directly (the azahar
# precedent): a combined `make pubnix-base datasette` fails with the
# reason instead of installing a record browser nothing can open.
$(call include-module,pkit)

.PHONY: datasette datasette-uninstall
datasette: sys-pkgs pkit
	@case "$${MACHINE_TYPE:-}" in
	termux | desktop) ;;
	pubnix | container)
	    echo "datasette: MACHINE_TYPE=$$MACHINE_TYPE has no display; the record GUI belongs to termux and desktop" >&2
	    exit 1
	    ;;
	*)
	    echo "datasette: MACHINE_TYPE unset; run a profile (make termux-base) or export it" >&2
	    exit 1
	    ;;
	esac
	"$(MODULES_DIR)/datasette/install"
	@$(mark-applied)

# Unlike the old pkit-gui (whose extras lived inside ~/projects/pkit),
# the datasette venv is this module's own: the verb uninstalls it for
# real, then forgets the stamp and the pins record so a later datasette
# re-installs instead of trusting state whose venv is gone.
datasette-uninstall:
	@pipx uninstall datasette || echo ":: datasette: no pipx venv to remove"
	rm -f "$(STATE_DIR)/modules/datasette"
	rm -rf "$${XDG_STATE_HOME:-$$HOME/.local/state}/system/tools/datasette"
endif
