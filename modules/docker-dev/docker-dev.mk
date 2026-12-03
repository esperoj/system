ifndef MOD_DOCKER_DEV
MOD_DOCKER_DEV := 1

# The dev container: the same disposable base image plus the CLI
# toolchain. GUI tools belong to the desktop profile, never here.
DOCKER_DEV_MODULES := docker-base dev
$(foreach d,$(DOCKER_DEV_MODULES),$(call include-module,$d))

.PHONY: docker-dev
docker-dev: sys-pkgs $(DOCKER_DEV_MODULES)
	@$(mark-applied)
endif
