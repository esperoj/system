# The Makefile layer itself: help stays current and the dry-run graph
# of the core profile resolves without touching the network.

load 'test_helper'

@test "help introduces the goals, including the suite" {
	run make -C "$REPO_ROOT" help
	[ "$status" -eq 0 ]
	case "$output" in
	*"Usage: make <target>"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"test"*) ;;
	*) return 1 ;;
	esac
}

@test "help lists every split profile" {
	run make -C "$REPO_ROOT" help
	[ "$status" -eq 0 ]
	for goal in container-base container-dev termux-base termux-dev pubnix-base pubnix-dev; do
		case "$output" in
		*"$goal"*) ;;
		*)
			echo "help is missing $goal"
			return 1
			;;
		esac
	done
}

@test "make -n base resolves the whole profile graph" {
	run make -C "$REPO_ROOT" -n base
	[ "$status" -eq 0 ]
	case "$output" in
	*"install-tool rclone"*) ;;
	*) return 1 ;;
	esac
}

@test "make update skips stamps whose module was removed" {
	state="$BATS_TEST_TMPDIR/state"
	mkdir -p "$state/modules"
	touch "$state/modules/pkit-meta"
	run make -C "$REPO_ROOT" STATE_DIR="$state" update
	[ "$status" -eq 0 ]
	case "$output" in
	*"skipping removed modules still stamped: pkit-meta"*) ;;
	*) return 1 ;;
	esac
}
