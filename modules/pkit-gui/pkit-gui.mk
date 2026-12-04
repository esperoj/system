ifndef MOD_PKIT_GUI
MOD_PKIT_GUI := 1

# The gui extra of pkit (upstream's `EXTRA=gui make install`), kept as
# its own module rather than a hardwired branch in pkit's install: one
# goal, one concern, and the profiles decide — termux-base and desktop
# carry it beside pkit; pubnix-base and container-base do not. The
# module also refuses the wrong machine type directly (the azahar
# precedent): a combined `make pubnix-base pkit-gui` fails with the
# reason instead of installing gui bits nothing can render.
$(call include-module,pkit)

.PHONY: pkit-gui pkit-gui-uninstall
pkit-gui: sys-pkgs pkit
	@case "$${MACHINE_TYPE:-}" in
	termux | desktop) ;;
	pubnix | container)
	    echo "pkit-gui: MACHINE_TYPE=$$MACHINE_TYPE has no display; the gui extra belongs to termux and desktop" >&2
	    exit 1
	    ;;
	*)
	    echo "pkit-gui: MACHINE_TYPE unset; run a profile (make termux-base) or export it" >&2
	    exit 1
	    ;;
	esac
	EXTRA=gui "$(MODULES_DIR)/pkit/install"
	@$(mark-applied)

# The gui extras live inside ~/projects/pkit; pkit-uninstall removes the
# clone (and them with it). This verb forgets the stamp and the
# lock-keyed inject record, so a later pkit-gui re-injects instead of
# trusting state whose venv is gone.
pkit-gui-uninstall:
	@echo ":: pkit-gui: extras live in ~/projects/pkit; make pkit-uninstall removes the clone"
	rm -f "$(STATE_DIR)/modules/pkit-gui" \
		"$${XDG_STATE_HOME:-$$HOME/.local/state}/system/tools/pkit-gui/lock"
endif
