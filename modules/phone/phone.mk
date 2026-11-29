ifndef MOD_PHONE
MOD_PHONE := 1

# Machine identity for recipes: the goal is the machine (see pubnix.mk).
export MACHINE_TYPE := phone

PHONE_MODULES := base restic
$(foreach d,$(PHONE_MODULES),$(call include-module,$d))

.PHONY: phone
phone: sys-pkgs $(PHONE_MODULES) .WAIT phone-pre
	@$(stow-module)
	echo "✓ Phone profile applied successfully."
	@$(mark-applied)

.PHONY: phone-pre
phone-pre:
	@echo "deb https://packages-cf.termux.dev/apt/termux-main stable main" > "$${PREFIX}/etc/apt/sources.list"
endif
