ifndef MOD_PKIT
MOD_PKIT := 1

# The pkit project: clone, config, plain install. Upstream's Makefile
# drives its install through pipx (PIPX ?= pipx), so the module owes the
# recipe a Python runtime on top of git and make: pipx as a system
# package where the distro ships one (Debian), python + pip on Termux
# (no pipx package there -- the install script drops pipx into
# ~/.local with them, the same user-local fallback shape stow and bats
# use). Still deliberately dev-free: no toolchain, no compilers. The gui
# extras are their own module (pkit-gui), keeping the plain install
# usable on every machine type.
PKIT_MODULES := git
$(foreach d,$(PKIT_MODULES),$(call include-module,$d))

DEBIAN_PKGS += pipx
TERMUX_PKGS += python python-pip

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
