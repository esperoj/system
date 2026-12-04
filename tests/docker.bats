# The Debian image build contract. Crow publishes both architectures
# from an amd64 host, so the arm64 leg runs under QEMU: binfmt does not
# carry setuid credentials to an emulated binary, and sudo cannot
# elevate there. The build phase must therefore install as root, keep
# user-local artifacts in esperoj's home through HOME, and hand the
# tree back before the image switches user.

load 'test_helper'

@test "the debian image bootstraps as root with esperoj's home" {
	dockerfile="$REPO_ROOT/Dockerfile"
	grep -qF 'HOME=/home/esperoj ./bootstrap ${PROFILE}' "$dockerfile"
	grep -qF 'chown -R esperoj:esperoj /home/esperoj' "$dockerfile"
	# The old build phase ran the profile as esperoj and used sudo for
	# the trailing cleanup; under QEMU that is exactly what failed.
	! grep -q 'sudo apt-get clean' "$dockerfile"
	! grep -q 'sudo rm -rf' "$dockerfile"
}

@test "the debian image still runs as esperoj with passwordless sudo" {
	dockerfile="$REPO_ROOT/Dockerfile"
	grep -q '^USER esperoj' "$dockerfile"
	grep -qF 'esperoj ALL=(ALL) NOPASSWD:ALL' "$dockerfile"
}
