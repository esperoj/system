ifndef MOD_PHONE
MOD_PHONE := 1

# Phone is an alias for the canonical Termux profile for now: same
# modules, same machine identity. `make phone` stays the familiar verb.
$(call include-module,termux-base)

.PHONY: phone phone-uninstall
phone: termux-base

phone-uninstall: termux-base-uninstall
endif
