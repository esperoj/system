ifndef MOD_PKIT
MOD_PKIT := 1

# The pkit project: clone, config, plain install. Upstream's Makefile
# drives its install through pipx (PIPX ?= pipx), so the module owes the
# recipe a Python runtime on top of git and make: pipx as a system
# package where the distro ships one (Debian); python, pip and
# ensurepip's wheels on Termux (no pipx package there -- the install
# script drops pipx into ~/.local with python + pip, the same
# user-local fallback shape stow and bats use). The wheels are not
# decoration: Termux builds python --without-ensurepip and splits them
# into their own recommends-only subpackage, pipx seeds its shared
# venv's pip through `python -m ensurepip` when its wheel glob comes
# back empty (CI died exactly there), and this module's explicit-only
# package policy strips recommends by design -- so the wheels are
# declared, the same reason python-pip is. With the wheel present
# pipx installs pip straight from it and never reaches for ensurepip;
# python3-venv is the same wheel-provider move on the Debian side.
# Still deliberately dev-free: no toolchain, no compilers. The record
# GUI's server (datasette) is its own module, keeping the plain install
# usable on every machine type.
PKIT_MODULES := git
$(foreach d,$(PKIT_MODULES),$(call include-module,$d))

DEBIAN_PKGS += pipx
TERMUX_PKGS += python python-pip python-ensurepip-wheels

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
