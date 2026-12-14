ifndef MOD_PKIT
MOD_PKIT := 1

# The pkit project: clone, config, plain install. Upstream's Makefile
# drives its install through pipx (PIPX ?= pipx), so the module owes the
# recipe a Python runtime on top of git and make: pipx as a system
# package where the distro ships one (Debian) or a pubnix host
# provisions it, python + pip on Termux -- where pipx cannot run at
# all. Its shared-pip era (the 1.19 line) walks every ancestor of the
# venv it is about to write and refuses when any is changeable by
# another account, and Android's /data/data is group-writable below
# every location HOME or PREFIX could offer, so the error's advice
# (set PIPX_HOME) has no answer there (CI round three died exactly
# there, one step past the round-two fix that let pipx reach the
# gate). The install script carries the Termux arm itself: a
# user-local pip install, the same fallback shape stow and bats use.
# python-ensurepip-wheels left with pipx -- it rode TERMUX_PKGS solely
# to feed pipx's shared-venv bootstrap (`python -m ensurepip`) on a
# python built --without-ensurepip, and the pip arm never asks for
# ensurepip; a phone that wants `python -m venv` installs the
# recommends-only subpackage itself. Still deliberately dev-free: no
# toolchain, no compilers, and no extras: upstream is stdlib-only and
# stateless.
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
