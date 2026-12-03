ifndef MOD_CONTAINER_BASE
MOD_CONTAINER_BASE := 1

# Machine identity for recipes: the goal is the machine (see pubnix.mk).
# `container` is the machine type the four-way rule names: termux,
# desktop, pubnix, container.
export MACHINE_TYPE := container

CONTAINER_BASE_MODULES := base pkit wireproxy
$(foreach d,$(CONTAINER_BASE_MODULES),$(call include-module,$d))

.PHONY: container-base
container-base: sys-pkgs $(CONTAINER_BASE_MODULES)
	@$(stow-module)
	echo "✓ Container base profile applied successfully."
	@$(mark-applied)
endif
