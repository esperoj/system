# The module contract: this is what "tests for all modules" means —
# every directory under modules/ is a module with a guarded makefile,
# and every module goal parses with both of its verbs, through the
# goal-driven inclusion the root Makefile performs for real.

load 'test_helper'

mods_list() {
        (cd "$REPO_ROOT/modules" && ls -d */ | tr -d '/')
}

profiles_list() {
        printf '%s\n' base desktop pubnix pubnix-base pubnix-dev \
                container-base container-dev termux-base termux-dev
}

@test "every module has a makefile behind an include guard" {
        broken=0
        while IFS= read -r mod; do
                mk="$REPO_ROOT/modules/$mod/$mod.mk"
                guard="MOD_$(printf '%s\n' "$mod" | tr 'a-z-' 'A-Z_')"
                if [ ! -f "$mk" ] || ! grep -q "ifndef $guard" "$mk"; then
                        echo "bad or missing makefile/guard: $mod"
                        broken=1
                fi
        done < <(mods_list)
        [ "$broken" -eq 0 ]
}

@test "every module goal parses" {
        run make -C "$REPO_ROOT" -n $(mods_list)
        [ "$status" -eq 0 ]
}

@test "every module carries a working -update verb" {
        updates=$(for m in $(mods_list); do printf '%s-update ' "$m"; done)
        run make -C "$REPO_ROOT" -n $updates
        [ "$status" -eq 0 ]
}

@test "every module carries a working -uninstall verb" {
        uninstalls=$(for m in $(mods_list); do printf '%s-uninstall ' "$m"; done)
        run make -C "$REPO_ROOT" -n $uninstalls
        [ "$status" -eq 0 ]
}

@test "every profile parses with all of its modules" {
        run make -C "$REPO_ROOT" -n $(profiles_list)
        [ "$status" -eq 0 ]
}

@test "on-demand emulator modules stay out of every profile" {
        for profile_mk in $(profiles_list); do
                if grep -qE 'pcsx2|ppsspp|azahar' "$REPO_ROOT/modules/$profile_mk/$profile_mk.mk"; then
                        echo "an emulator leaked into profile: $profile_mk"
                        return 1
                fi
        done
}

@test "every split profile keeps its base half dev-free" {
        for pair in container pubnix termux; do
                upper=$(printf '%s\n' "$pair" | tr 'a-z-' 'A-Z_')
                list=$(sed -n "s/^${upper}_BASE_MODULES := //p" "$REPO_ROOT/modules/$pair-base/$pair-base.mk")
                [ -n "$list" ] || {
                        echo "missing base module list: $pair"
                        return 1
                }
                case " $list " in
                *" dev "*) echo "dev leaked into $pair-base"; return 1 ;;
                esac
        done
}

@test "every dev profile is its base plus the CLI dev module" {
        for pair in container pubnix termux; do
                upper=$(printf '%s\n' "$pair" | tr 'a-z-' 'A-Z_')
                list=$(sed -n "s/^${upper}_DEV_MODULES := //p" "$REPO_ROOT/modules/$pair-dev/$pair-dev.mk")
                [ "$list" = "$pair-base dev" ] || {
                        echo "unexpected $pair-dev module list: '$list'"
                        return 1
                }
        done
}

@test "the old pubnix goal remains an alias for pubnix-dev" {
        grep -q '^pubnix: pubnix-dev$' "$REPO_ROOT/modules/pubnix/pubnix.mk"
}

@test "the dev module stays CLI-only; GUI tools live in desktop" {
        if grep -Eq 'firefox|keepassxc|fcitx|xclip|anki|emacs' "$REPO_ROOT/modules/dev/dev.mk"; then
                echo "a GUI tool leaked into dev"
                return 1
        fi
}

@test "the machine-type rule is termux, desktop, pubnix, container" {
        # Every profile env file exports one of the four machine types,
        # and the goals parse against them (bootstrap maps the same
        # names; the phone alias is gone).
        for env in termux-base/dotfiles/.config/env/termux.env \
                desktop/dotfiles/.config/env/desktop.env \
                pubnix-base/dotfiles/.config/env/pubnix.env \
                container-base/dotfiles/.config/env/container.env; do
                grep -q '^MACHINE_TYPE="${MACHINE_TYPE:-\(termux\|desktop\|pubnix\|container\)}"$' \
                        "$REPO_ROOT/modules/$env" || {
                        echo "bad machine identity in $env"
                        return 1
                }
        done
        for goal in termux-base termux-dev desktop pubnix-base pubnix-dev \
                container-base container-dev; do
                run make -C "$REPO_ROOT" -n "$goal"
                [ "$status" -eq 0 ] || {
                        echo "profile goal failed to parse: $goal"
                        return 1
                }
        done
}

@test "the desktop profile carries the input-method module" {
        grep -q 'fcitx' "$REPO_ROOT/modules/desktop/desktop.mk"
}

@test "the backup recipe accepts the termux identity and hosts on NODE_NAME" {
        run make -C "$REPO_ROOT" -f modules/recipes/dotfiles/recipes/backup.mk \
                MACHINE_TYPE=termux -n info
        [ "$status" -eq 0 ] || echo "backup recipe rejected MACHINE_TYPE=termux"
        # RESTIC_HOST is the node name, not the machine type: an explicit
        # NODE_NAME wins, and without one the machine type is the default.
        host=$(make -C "$REPO_ROOT" -f modules/recipes/dotfiles/recipes/backup.mk \
                MACHINE_TYPE=termux NODE_NAME=squire -pn info 2>/dev/null |
                grep '^RESTIC_HOST' || true)
        [ -n "$host" ] || {
                echo "backup recipe did not set RESTIC_HOST"
                return 1
        }
        printf '%s\n' "$host" | grep -q 'squire' || {
                echo "RESTIC_HOST ignored NODE_NAME: $host"
                return 1
        }
}

@test "every profile base carries pkit; gui rides on termux and desktop only" {
        grep -q 'pkit' "$REPO_ROOT/modules/termux-base/termux-base.mk"
        grep -q 'pkit' "$REPO_ROOT/modules/pubnix-base/pubnix-base.mk"
        grep -q 'pkit' "$REPO_ROOT/modules/container-base/container-base.mk"
        grep -q 'pkit' "$REPO_ROOT/modules/desktop/desktop.mk"
        grep -q 'pkit-gui' "$REPO_ROOT/modules/termux-base/termux-base.mk"
        grep -q 'pkit-gui' "$REPO_ROOT/modules/desktop/desktop.mk"
        for profile_mk in pubnix-base container-base; do
                if grep -q 'pkit-gui' "$REPO_ROOT/modules/$profile_mk/$profile_mk.mk"; then
                        echo "pkit-gui leaked into $profile_mk"
                        return 1
                fi
        done
}

@test "the README's DESKTOP_MODULES example tracks desktop.mk" {
        mk_list=$(sed -n 's/^DESKTOP_MODULES := //p' "$REPO_ROOT/modules/desktop/desktop.mk")
        readme_list=$(sed -n 's/^DESKTOP_MODULES := //p' "$REPO_ROOT/README.org")
        [ -n "$mk_list" ]
        [ "$mk_list" = "$readme_list" ]
}

@test "the pkit module declares the python runtime its install runs through" {
        # pkit's upstream Makefile drives its install with pipx (PIPX ?=
        # pipx); CI failed at `make install` (pipx: No such file or
        # directory) everywhere the old "git and make only" claim met a host
        # without it. The contract: a package where the distro ships one,
        # python + pip on Termux (no pipx package there), and the install
        # script's user-local pipx fallback carrying the rest.
        #
        # The second CI round failed one layer deeper, and the declaration
        # grew with it: pipx reached its shared-venv bootstrap and died at
        # `python -m ensurepip` (FileNotFoundError, the bundled pip wheel),
        # because Termux builds python --without-ensurepip and ships the
        # wheels as a recommends-only subpackage -- one the explicit-only
        # package policy strips, exactly as it would strip python-pip were
        # it not declared. The wheels are therefore part of the contract:
        # with them pipx installs pip straight from the wheel and never
        # calls ensurepip.
        grep -q 'DEBIAN_PKGS += pipx' "$REPO_ROOT/modules/pkit/pkit.mk"
        grep -q 'TERMUX_PKGS += python python-pip python-ensurepip-wheels' "$REPO_ROOT/modules/pkit/pkit.mk"
        grep -q 'pip install --user pipx' "$REPO_ROOT/modules/pkit/install"
}

@test "the pkit extra builds PyYAML into a wheelhouse for termux's wheels-only inject" {
        # The third CI round failed one layer deeper still: the gui
        # extra's inject (upstream's Makefile, pin by pin with the TUR
        # index and wheels-only) died resolving datasette, whose own
        # PyYAML>=5.3 dependency has no binary an android-tagged python
        # may use -- PyPI ships PyYAML only as platform wheels for the
        # glibc world, and TUR has not built it. The seed that was tried
        # next could never work: upstream's install target reruns
        # `pipx install --force` after the seed and recreates the venv.
        # Allowing the inject to build PyYAML is not enough either: its
        # pyproject asks for Cython on Python >= 3.13, Cython has no
        # Android wheel, and Cython's sdist needs a compiler. So the
        # module builds the one wheel itself with no build isolation
        # (pre-generated C, falling back to pure Python without a
        # compiler), puts it in a wheelhouse, and exports PIP_FIND_LINKS
        # so upstream's wheels-only inject finds it. No Cython, no
        # compiler, no Rust.
        grep -q 'build_termux_extra_wheel "$dir" "$EXTRA"' "$REPO_ROOT/modules/pkit/install"
        grep -qF 'pipx runpip pkit wheel --no-build-isolation --no-deps' "$REPO_ROOT/modules/pkit/install"
        grep -q -- '--no-binary pyyaml' "$REPO_ROOT/modules/pkit/install"
        grep -q 'PIP_FIND_LINKS' "$REPO_ROOT/modules/pkit/install"
        # the wheelhouse also rides the inject's own --pip-args, so the
        # link is recorded in the log and does not depend on make/pipx
        # forwarding the environment
        grep -q 'PIPFLAGS=' "$REPO_ROOT/modules/pkit/install"
        grep -qF -- '--find-links $EXTRA_WHEELHOUSE' "$REPO_ROOT/modules/pkit/install"
        # termux-only: the desktop inject resolves PyPI's platform wheel
        # on its own
        grep -qF '[ "$DISTRO" = "termux" ]' "$REPO_ROOT/modules/pkit/install"
        # no seed path: it ran before `pipx install --force` recreated
        # the venv, so its packages never reached the inject
        ! grep -q 'pipx runpip pkit install -r' "$REPO_ROOT/modules/pkit/install"
}

@test "the pkit wheelhouse key cannot be split by PIP_FIND_LINKS" {
        # PIP_FIND_LINKS is whitespace-separated. The first wheelhouse key
        # was sysconfig's platform plus the python version, i.e.
        # "android-24-x86_64 3.14"; pip split that into two missing paths,
        # so the inject failed on PyYAML exactly as before even though the
        # wheel had just been built. The key must stay space-free.
        ! grep -q 'key=.*sysconfig.get_platform' "$REPO_ROOT/modules/pkit/install"
        grep -q 'key=.*platform.machine' "$REPO_ROOT/modules/pkit/install"
        key=$(python3 -c 'import platform, sys; print("%s-%s-py%d.%d" % (platform.system().lower(), platform.machine(), *sys.version_info[:2]))')
        case $key in
        *[[:space:]]*)
                echo "wheelhouse key contains whitespace: $key"
                return 1
                ;;
        esac
        [ -n "$key" ]
}

@test "the termux mirror policy lives in install-sys-pkg, before its first apt" {
        # One place writes sources.list, and it is the one every termux
        # package install flows through -- pinned before apt update, so the
        # commissioning downloads ride the mirror (CI measured minutes per
        # package through the default CDN). termux-base.mk only points here.
        grep -q 'TERMUX_MIRROR' "$REPO_ROOT/modules/bin/dotfiles/.local/bin/install-sys-pkg"
        if grep -q 'sources.list' "$REPO_ROOT/modules/termux-base/termux-base.mk"; then
                echo "termux-base.mk still writes sources.list; install-sys-pkg owns the pin"
                return 1
        fi
}

@test "the dev module guarantees the test toolchain it declares" {
        grep -q 'bats' "$REPO_ROOT/modules/dev/dev.mk"
        grep -q 'shellcheck' "$REPO_ROOT/modules/dev/dev.mk"
        grep -q 'shfmt' "$REPO_ROOT/modules/dev/dev.mk"
}

@test "module fetch patterns ask the OS engine for the architecture" {
        # The fetch engine substitutes {ARCH}/{XARCH}/{UARCH}, so a pattern
        # hardcoding one architecture would silently break the other native
        # runner (amd64 vs arm64). Upstreams that publish only one arch are
        # guarded in their modules instead of pretending to match.
        if grep -rnE --include='*.mk' \
                '(install-tool|fetch-bin).*(amd64|x86_64|aarch64|arm64|x64)' \
                "$REPO_ROOT/modules"; then
                echo "hardcoded architecture in a module fetch pattern"
                return 1
        fi
}
