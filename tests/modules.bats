# The module contract: this is what "tests for all modules" means —
# every directory under modules/ is a module with a guarded makefile,
# and every module goal parses with both of its verbs, through the
# goal-driven inclusion the root Makefile performs for real.

load 'test_helper'

mods_list() {
	(cd "$REPO_ROOT/modules" && ls -d */ | tr -d '/')
}

profiles_list() {
	printf '%s\n' base desktop phone pubnix pubnix-base pubnix-dev \
		docker-base docker-dev termux-base termux-dev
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
	for pair in docker pubnix termux; do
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
	for pair in docker pubnix termux; do
		upper=$(printf '%s\n' "$pair" | tr 'a-z-' 'A-Z_')
		list=$(sed -n "s/^${upper}_DEV_MODULES := //p" "$REPO_ROOT/modules/$pair-dev/$pair-dev.mk")
		[ "$list" = "$pair-base dev" ] || {
			echo "unexpected $pair-dev module list: '$list'"
			return 1
		}
	done
}

@test "phone is an alias for the canonical Termux profile" {
	grep -q '^phone: termux-base$' "$REPO_ROOT/modules/phone/phone.mk"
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

@test "the backup recipe accepts the termux and phone identities" {
	for identity in termux phone; do
		run make -C "$REPO_ROOT" -f modules/recipes/dotfiles/recipes/backup.mk \
			MACHINE_TYPE="$identity" -n info
		[ "$status" -eq 0 ] || {
			echo "backup recipe rejected MACHINE_TYPE=$identity"
			return 1
		}
	done
}

@test "the desktop profile carries the input-method module" {
	grep -q 'fcitx' "$REPO_ROOT/modules/desktop/desktop.mk"
}

@test "the README's DESKTOP_MODULES example tracks desktop.mk" {
	mk_list=$(sed -n 's/^DESKTOP_MODULES := //p' "$REPO_ROOT/modules/desktop/desktop.mk")
	readme_list=$(sed -n 's/^DESKTOP_MODULES := //p' "$REPO_ROOT/README.org")
	[ -n "$mk_list" ]
	[ "$mk_list" = "$readme_list" ]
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
