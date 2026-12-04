ARG REGISTRY_PROXY=""
ARG DEBIAN_VERSION=13-slim

FROM ${REGISTRY_PROXY}docker.io/library/debian:${DEBIAN_VERSION}

# One Debian image, two profiles: base (the tools layer) and dev (base +
# the CLI toolchain). The build arg selects which profile bootstrap
# applies; the image tag names it.
ARG PROFILE=container-base
ARG MACHINE_TYPE=container

# Machine identity is an environment variable: the container names itself,
# and `docker run -e MACHINE_TYPE=pubnix` turns the image into a faithful
# pubnix rehearsal (its passwordless sudo is then ignored, exactly as the
# shared host's sudo is).
ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C \
    LC_ALL=C \
    MACHINE_TYPE=${MACHINE_TYPE}

RUN echo 'APT::Install-Recommends "0";' > /etc/apt/apt.conf.d/99no-recommends && \
    echo 'APT::Install-Suggests "0";' >> /etc/apt/apt.conf.d/99no-recommends && \
    echo "path-exclude=/usr/share/man/*" > /etc/dpkg/dpkg.cfg.d/excludes && \
    echo "path-exclude=/usr/share/doc/*" >> /etc/dpkg/dpkg.cfg.d/excludes && \
    echo "path-include=/usr/share/doc/*/copyright" >> /etc/dpkg/dpkg.cfg.d/excludes
RUN apt-get update && apt-get install -y --no-install-recommends \
        sudo \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* \
    && useradd -m -s /bin/bash -G sudo esperoj \
    && echo "esperoj ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/esperoj \
    && chmod 0440 /etc/sudoers.d/esperoj \
    && mkdir -p /home/esperoj/projects/system \
    && chown -R esperoj:esperoj /home/esperoj/projects

# Only what commissioning reads precedes the expensive layer --
# bootstrap, Makefile, modules/ -- so a README, test or docs edit re-runs
# nothing below (docs/ and ISSUES.org never enter the image at all; see
# .dockerignore).
COPY --chown=esperoj:esperoj bootstrap Makefile /home/esperoj/projects/system/
COPY --chown=esperoj:esperoj modules /home/esperoj/projects/system/modules

WORKDIR /home/esperoj/projects/system

# Run the profile as root, not as esperoj through sudo. Crow publishes
# both architectures from an amd64 host, so the arm64 leg executes under
# QEMU; binfmt does not carry setuid credentials to an emulated binary,
# and the emulated sudo therefore cannot elevate ("effective uid is not
# 0"). Root installs the same packages directly, while HOME keeps every
# user-local artifact -- dotfiles, pipx, fetched tools -- in esperoj's
# home exactly as before. The final chown hands the tree back, so the
# running image is the same user with the same passwordless sudo.
RUN rm -rf /home/esperoj/.bashrc /home/esperoj/.profile \
    && HOME=/home/esperoj ./bootstrap ${PROFILE} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* \
    && chown -R esperoj:esperoj /home/esperoj

# The repository's own documentation and suite ride beside the
# commissioned tree -- the dev image ships bats, so `make test` works
# inside it -- but land after commissioning: editing them costs one COPY
# layer, not a re-run of the bootstrap above.
COPY --chown=esperoj:esperoj README.org /home/esperoj/projects/system/README.org
COPY --chown=esperoj:esperoj tests /home/esperoj/projects/system/tests

USER esperoj
WORKDIR /home/esperoj

CMD ["/bin/bash"]
