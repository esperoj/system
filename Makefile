.ONESHELL:
.SHELLFLAGS = -eu -c
MAKEFLAGS   += -j
SHELL       := /bin/sh
.DEFAULT_GOAL := help
.DELETE_ON_ERROR:

MODULES_DIR := $(CURDIR)/modules
STATE_DIR   := $(CURDIR)/.state
BIN_DIR     := $(MODULES_DIR)/bin/dotfiles/.local/bin
LIB_DIR     := $(MODULES_DIR)/lib/dotfiles/.local/lib
PATH        := $(BIN_DIR):$(HOME)/.local/bin:$(PATH)

export PATH LIB_DIR MODULES_DIR STATE_DIR

# --- Shared Recipe Macros ---
# Stow the current target's module into $TARGET.
# Recursive '=' on purpose: $@ must expand at recipe time, not definition time.
stow-module = MODULES_DIR="$(MODULES_DIR)/$@" dot apply dotfiles
# Record that the current target's module ran to completion: the membership
# line that scopes `make update` / `make uninstall` (nothing more). Stamps are
# disposable with the rest of .state/; re-running a profile rebuilds them.
mark-applied = mkdir -p "$(STATE_DIR)/modules" && touch "$(STATE_DIR)/modules/$@"

# --- The One Include Idiom ---
# Every module inclusion — goal-driven here, profile-driven in the module
# makefiles — goes through include-module, which reads a module once per
# run: the seen check lives in the macro itself, so it holds for every
# caller (the GOALS loop here and the module lists alike) — a combined
# invocation like `make base pkit-archive` reaches vault through two lists
# and used to read vault.mk twice, tripping make's scanner on its if/else
# recipe (the `else` reads as a recipe before any target).
# That is a correctness rule, not an optimization: make's conditional
# scanner cannot skip a guarded file whose recipes open lines with shell
# conditional words (if/else/fi). Keep such logic in module scripts;
# vault.mk's if/else recipe stays single-read behind this macro.
MODULE_SEEN :=
include-module = $(if $(filter $1,$(MODULE_SEEN)),,$(eval MODULE_SEEN += $1)$(eval -include modules/$1/$1.mk))

# --- Goal-Driven Dynamic Inclusion ---
# $(sort) also removes duplicates, so goals are unique + sorted.
# Verb goals are normalised to their module first: `make rclone-update`
# loads rclone.mk, where the explicit verb rule lives beside the install
# rule. The global verbs (update, uninstall) load every module recorded as
# applied (.state/modules/*), so each one's verb rules are visible too.
APPLIED_ALL := $(notdir $(wildcard $(STATE_DIR)/modules/*))
# A stamp outlives the module it named (pkit-meta and datasette were
# retired upstream): `make update` must skip it loudly, not die on a
# -update target no makefile defines any more.
APPLIED := $(foreach m,$(APPLIED_ALL),$(if $(wildcard $(MODULES_DIR)/$(m)/$(m).mk),$(m)))
ORPHANS := $(filter-out $(APPLIED),$(APPLIED_ALL))
GOALS := $(sort $(if $(MAKECMDGOALS),$(MAKECMDGOALS),help) $(if $(filter update uninstall,$(MAKECMDGOALS)),$(APPLIED)))
GOALS := $(sort $(patsubst %-uninstall,%,$(patsubst %-update,%,$(GOALS))))
$(foreach g,$(GOALS),$(call include-module,$(g)))

# --- Export Accumulated Sets to Subprocesses ---
export COMMON_PKGS DEBIAN_PKGS TERMUX_PKGS ALPINE_PKGS FREEBSD_PKGS

# --- System Package Barrier (package-set-keyed stamp) ---
# One stamp per exact accumulated package set (all distro lists hashed
# together after every module has parsed, above). Consequences:
#   - re-running the same profile with no package changes is a no-op;
#   - switching or combining goals (make desktop lint) never reinstalls;
#   - a module edit that changes any package list produces a new key and
#     installs exactly once;
#   - switching back to a previous profile reuses its stamp.
# Old stamps linger in .state/ until `make clean-state`; the directory is
# disposable at any moment.
PKG_SET := common=$(COMMON_PKGS) debian=$(DEBIAN_PKGS) termux=$(TERMUX_PKGS) alpine=$(ALPINE_PKGS) freebsd=$(FREEBSD_PKGS)
PKG_KEY := $(shell printf '%s' '$(PKG_SET)' | cksum | cut -d' ' -f1)
STAMP := $(STATE_DIR)/sys-pkgs-$(PKG_KEY).stamp

$(STAMP):
	@mkdir -p $(STATE_DIR)
	install-sys-pkg
	touch $@

.PHONY: sys-pkgs clean-state help lint fmt review setup-remotes update uninstall test test-emacs

sys-pkgs: $(STAMP)

clean-state:
	rm -rf $(STATE_DIR)

# --- Module Verbs: <module>-update / <module>-uninstall ---
# Two generic pattern rules give every module goal its verbs; a module that
# needs more declares an explicit rule, which always beats the pattern (the
# same precedence make uses everywhere). Defaults, honestly minimal:
#
#   %-update      re-apply the goal: stow relinks whatever `git pull` brought,
#                 the package barrier and PATH guards skip finished work.
#   %-uninstall   unstow the module's dotfiles, drop fetched tools that
#                 install-tool recorded, remove the bash completion
#                 `completion` wrote, forget the applied stamp. System
#                 packages are the host's, and are reported, not removed.
%-update: %
	@echo ":: $* re-applied"
%-uninstall:
	@if [ -d "$(MODULES_DIR)/$*/dotfiles" ]; then
	    MODULES_DIR="$(MODULES_DIR)/$*" dot remove dotfiles
	fi
	if [ -d "$${XDG_STATE_HOME:-$$HOME/.local/state}/system/tools/$*" ]; then
	    uninstall-tool "$*"
	fi
	rm -f "$(STATE_DIR)/modules/$*" \
	    "$${XDG_DATA_HOME:-$$HOME/.local/share}/bash-completion/completions/$*"
	echo ":: $* uninstalled (system packages, if any, remain the host's)"

# `make update`: every module recorded applied, in one DAG, one process.
# Fetched tools re-download only when upstream actually changed; everything
# else re-applies with skips. An empty record set (fresh clone, clean-state)
# says so loudly instead of guessing.
update: $(APPLIED:%=%-update)
	@test -n "$(APPLIED)" || echo "update: nothing recorded in $(STATE_DIR)/modules/ — run a profile first, then re-run"
	@if [ -n "$(ORPHANS)" ]; then
	    echo "update: skipping removed modules still stamped: $(ORPHANS)"
	    echo "        remove .state/modules/<name> (or make clean-state) to forget them"
	fi

# `make uninstall` is deliberately not a bulk verb: removal should name its
# module. Point at the per-module verbs and list what this node recorded.
uninstall:
	@echo "Usage: make <module>-uninstall   (e.g. make rclone-uninstall make shell-uninstall)"
	echo "Bulk removal is deliberate: it would unlink user-local files sight unseen."
	echo "Modules recorded applied on this node: $(APPLIED)"

# --- Shared Shell Script Finder ---
FIND_SHELL = find bootstrap modules -type f \( -name '*.sh' -o -name 'configure' -o -name 'install' -o -name 'uninstall' -o -name 'setup' -o -name 'bootstrap' -o -name 'clone-dep' -o -name 'run' -o -path '*/.local/bin/*' -o -path '*/.local/lib/sh/*' \) -print0

help:
	@echo "Usage: make <target>"
	echo ""
	echo "Primary targets:"
	echo "  base            Core profile: tools only, no secrets (every node)"
	echo "  desktop         Debian desktop node (base + dev + GUI)"
	echo "  termux-base     Termux mobile node (base + pkit + restic)"
	echo "  termux-dev      Termux mobile node plus the CLI dev toolchain"
	echo "  pubnix-base     Rootless shared UNIX node (base + pkit + cron + wireproxy)"
	echo "  pubnix-dev      Rootless shared UNIX node plus the CLI dev toolchain"
	echo "  container-base  Container base image environment (base + pkit + wireproxy)"
	echo "  container-dev   Container base plus the CLI dev toolchain"
	echo "  pubnix          Alias for pubnix-dev"
	echo ""
	echo "Secrets (after the vault arrives):"
	echo "  vault        Apply vault modules (VAULT_MODULES, default ssh base git rclone)"
	echo ""
	echo "Submodule targets:"
	echo "  emacs, git, dev, wireproxy, pkit-archive, ..."
	echo ""
	echo "Utility targets:"
	echo "  help         Show this help"
	echo "  test         Run the bats suite in tests/ (make dev installs bats)"
	echo "  test-emacs   Run the Emacs ERT suite (needs emacs)"
	echo "  lint         Run shellcheck and shfmt checks (read-only)"
	echo "  fmt          Format shell scripts in-place using shfmt"
	echo "  review       Run Aider review on the latest commit"
	echo "  clean-state  Wipe .state/ cache to force package reinstall"
	echo ""
	echo "Module verbs (every module goal has them):"
	echo "  <m>-update    refresh one module, e.g. make rclone-update"
	echo "  <m>-uninstall remove one module, e.g. make rclone-uninstall"
	echo "  update        refresh every module recorded applied (fetched"
	echo "                tools re-download only when upstream changed)"

# --- Test Suite --------------------------------------------------------
# bats over tests/: contract tests for the module layer and behaviour
# tests for the CLIs, all hermetic (mocks, sandbox HOMEs, no network).
# The Emacs ERT suite runs beside it when emacs is present; a node
# without emacs says so and still gets the bats result. The runner is
# the one tool make dev guarantees everywhere.
test:
	@if command -v bats >/dev/null 2>&1; then
	    echo ":: Running bats test suite..."
	    bats tests
	else
	    echo "test: bats not found; run 'make dev' (or install bats-core) first" >&2
	    exit 1
	fi
	@if command -v emacs >/dev/null 2>&1; then
	    echo ":: Running Emacs ERT suite..."
	    emacs -Q --batch -l tests/emacs/run-tests.el
	else
	    echo ":: emacs not found; skipping the Emacs ERT suite" >&2
	fi

test-emacs:
	@if command -v emacs >/dev/null 2>&1; then
	    emacs -Q --batch -l tests/emacs/run-tests.el
	else
	    echo "test-emacs: emacs not found; install emacs-nox or the termux-base profile first" >&2
	    exit 1
	fi

lint:
	@rc=0
	if command -v shellcheck >/dev/null 2>&1; then
	    echo ":: Running shellcheck..."
	    $(FIND_SHELL) | xargs -0 -r shellcheck || rc=1
	else
	    echo "lint: shellcheck not found; skipping"
	fi
	if command -v shfmt >/dev/null 2>&1; then
	    echo ":: Running shfmt check..."
	    $(FIND_SHELL) | xargs -0 -r shfmt -d || rc=1
	else
	    echo "lint: shfmt not found; skipping"
	fi
	exit $$rc

fmt:
	@if command -v shfmt >/dev/null 2>&1; then
	    echo ":: Formatting shell scripts with shfmt..."
	    $(FIND_SHELL) | xargs -0 -r shfmt -w
	    echo "✓ Formatting complete."
	else
	    echo "fmt: shfmt not found; please install shfmt to format code."
	    exit 1
	fi

review:
	@if ! command -v aider >/dev/null 2>&1; then
	    echo "review: aider not found; please install aider-chat to run reviews." >&2
	    exit 1
	fi
	echo ":: Running Aider review on latest commit..."
	msg_file=$$(mktemp)
	trap 'rm -f "$$msg_file"' EXIT INT TERM
	cat <<-'MSG' > "$$msg_file"
	Review the latest commit against the design principles, constraints, and architecture outlined in README.org and the codebase structure.
	Identify any bugs, architectural deviations, or unnecessary complexity.
	Latest Commit Diff:
	MSG
	git show HEAD >> "$$msg_file"
	model="$${AIDER_MODEL:-gemini/gemini-flash-latest}"
	aider --model "$$model" --read README.org --message-file "$$msg_file"

setup-remotes:
	@git config --remove-section remote.origin
	git remote add origin git@github.com:esperoj/system.git
	git remote set-url --push origin git@github.com:esperoj/system.git
	git remote set-url --add --push origin git@codefloe.com:esperoj/system.git
	echo "Remotes configured:"
	git remote -v
