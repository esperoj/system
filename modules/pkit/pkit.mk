ifndef MOD_PKIT
MOD_PKIT := 1

# The pkit project: clone, config, plain install. Deliberately dev-free:
# the phone runs pkit from termux-base, which has no CLI toolchain —
# pkit needs only git (the clone, and the push setup-remotes configures)
# and make (through the sys-pkgs barrier), so git is the one dependency
# declared here. The gui extras are their own module (pkit-gui), keeping
# the plain install usable on every machine type.
PKIT_MODULES := git
$(foreach d,$(PKIT_MODULES),$(call include-module,$d))

.PHONY: pkit pkit-uninstall
pkit: sys-pkgs $(PKIT_MODULES)
	@$(stow-module)
	"$(MODULES_DIR)/pkit/install"
	@$(mark-applied)

pkit-uninstall:
	@echo ":: removing ~/projects/pkit (a git clone; re-clonable)"
	rm -rf "$$HOME/projects/pkit"
	rm -f "$(STATE_DIR)/modules/pkit"
endif
