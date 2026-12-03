ifndef MOD_CONTAINER_DEV
MOD_CONTAINER_DEV := 1

# The dev container: the same disposable base image plus the CLI
# toolchain. GUI tools belong to the desktop profile, never here.
CONTAINER_DEV_MODULES := container-base dev
$(foreach d,$(CONTAINER_DEV_MODULES),$(call include-module,$d))

.PHONY: container-dev
container-dev: sys-pkgs $(CONTAINER_DEV_MODULES)
	@$(mark-applied)
endif
