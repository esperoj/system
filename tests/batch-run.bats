# batch-run — the system batch engine: one command per stdin item through
# GNU parallel, with a persistent joblog. The contract is the same one the
# pkit docs rely on: resume without repeating successes, retry failures,
# and shard a stream exactly once.

load 'test_helper'

BATCH="$REPO_ROOT/modules/bin/dotfiles/.local/bin/batch-run"
BASH="$(command -v bash)"

setup() {
	sandbox
}

needs_parallel() {
	command -v parallel >/dev/null 2>&1 || skip "GNU parallel not installed"
}

joblog_rows() {
	if [ -f "$1" ]; then
		awk -F'\t' '$1 ~ /^[0-9]+$/ { n++ } END { print n + 0 }' "$1"
	else
		echo 0
	fi
}

# A shard run over ITEMS; stdout keeps parallel's tagged lines.
run_shard() {
	local shard=$1 log=$2
	shift 2
	local -a items=("$@")
	if [ "${#items[@]}" -eq 0 ]; then
		items=("${ITEMS[@]}")
	fi
	run bash -c 'shard=$1; log=$2; shift 2
		printf "%s\n" "$@" | batch-run --shard "$shard" --log "$log" -- echo got-{}' \
		_ "$shard" "$log" "${items[@]}"
}

# The job output with parallel's "item<TAB>" tag stripped.
shard_outputs() {
	printf '%s\n' "$output" | sed -n 's/^[^\t]*\t//p' | sort
}

ITEMS=()
for i in $(seq -w 0 23); do
	ITEMS+=("item-$i")
done

@test "batch-run is executable and parses" {
	[ -x "$BATCH" ]
	bash -n "$BATCH"
}

@test "help documents the options" {
	run batch-run --help
	[ "$status" -eq 0 ]
	case "$output" in
	*"--shard"*) ;;
	*) return 1 ;;
	esac
}

@test "runs every item and records the joblog" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/batch.tsv"
	run bash -c 'printf "a\nb\nc\n" | batch-run --log "$1" -- echo hi-{}' _ "$log"

	[ "$status" -eq 0 ]
	case "$output" in
	*"3 ok, 0 failed, 0 skipped"*) ;;
	*) return 1 ;;
	esac
	[ "$(joblog_rows "$log")" -eq 3 ]
}

@test "failed jobs exit one and are listed" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/batch.tsv"
	run bash -c 'printf "a\nb\n" | batch-run --log "$1" -- "case {} in b) exit 3;; esac; echo ok-{}"' _ "$log"

	[ "$status" -eq 1 ]
	case "$output" in
	*"1 ok, 1 failed"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"failed jobs"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"case b in"*) ;;
	*) return 1 ;;
	esac
}

@test "resume skips succeeded and retries failed" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/batch.tsv"
	run bash -c 'printf "a\nb\n" | batch-run --log "$1" -- "case {} in b) exit 3;; esac; echo ok-{}"' _ "$log"
	[ "$status" -eq 1 ]

	run bash -c 'printf "a\nb\n" | batch-run --log "$1" -- echo ok-{}' _ "$log"
	[ "$status" -eq 0 ]
	case "$output" in
	*"1 ok, 0 failed, 1 skipped"*) ;;
	*) return 1 ;;
	esac
	[ "$(joblog_rows "$log")" -eq 3 ] # two + the retried failure
}

@test "fresh discards the joblog" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/batch.tsv"
	run bash -c 'printf "x\n" | batch-run --log "$1" -- echo one-{}' _ "$log"
	run bash -c 'printf "x\n" | batch-run --log "$1" --fresh -- echo two-{}' _ "$log"

	[ "$status" -eq 0 ]
	case "$output" in
	*"1 ok, 0 failed, 0 skipped"*) ;;
	*) return 1 ;;
	esac
	case "$output" in
	*"two-x"*) ;;
	*) return 1 ;;
	esac
}

@test "NUL-separated items with spaces, quotes and newlines" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/batch.tsv"
	items=(plain "with space" "with'quote" 'with"dq' $'new\nline')
	run bash -c 'log=$1; shift; printf "%s\0" "$@" | batch-run --log "$log" -- echo got-{}' \
		_ "$log" "${items[@]}"

	[ "$status" -eq 0 ]
	case "$output" in
	*"5 ok, 0 failed"*) ;;
	*) return 1 ;;
	esac

	# the resume path must recognize them too, not re-run
	run bash -c 'log=$1; shift; printf "%s\0" "$@" | batch-run --log "$log" -- echo got-{}' \
		_ "$log" "${items[@]}"
	case "$output" in
	*"0 ok, 0 failed, 5 skipped"*) ;;
	*) return 1 ;;
	esac
}

@test "empty stdin is a clean no-op" {
	needs_parallel
	run bash -c 'printf "" | batch-run --log "$1" -- echo x-{}' _ "$BATS_TEST_TMPDIR/batch.tsv"

	[ "$status" -eq 0 ]
	case "$output" in
	*"0 items"*) ;;
	*) return 1 ;;
	esac
}

@test "missing command is a usage error" {
	needs_parallel
	run batch-run --log "$BATS_TEST_TMPDIR/b.tsv"
	[ "$status" -eq 2 ]
}

@test "default log derives from the command" {
	needs_parallel
	dir="$BATS_TEST_TMPDIR/work"
	mkdir -p "$dir"
	run bash -c 'cd "$1" && printf "a\nb\n" | batch-run -- echo got-{}' _ "$dir"

	[ "$status" -eq 0 ]
	logs=("$dir"/logs/batch-*.tsv)
	[ "${#logs[@]}" -eq 1 ]
	[ -f "${logs[0]}" ]
	[ "$(joblog_rows "${logs[0]}")" -eq 2 ]
}

@test "default log resumes the same command" {
	needs_parallel
	dir="$BATS_TEST_TMPDIR/work"
	mkdir -p "$dir"
	run bash -c 'cd "$1" && printf "a\nb\n" | batch-run -- echo got-{}' _ "$dir"
	run bash -c 'cd "$1" && printf "a\nb\n" | batch-run -- echo got-{}' _ "$dir"

	[ "$status" -eq 0 ]
	case "$output" in
	*"0 ok, 0 failed, 2 skipped"*) ;;
	*) return 1 ;;
	esac
}

@test "default log separates different commands" {
	needs_parallel
	dir="$BATS_TEST_TMPDIR/work"
	mkdir -p "$dir"
	run bash -c 'cd "$1" && printf "a\n" | batch-run -- echo one-{}' _ "$dir"
	run bash -c 'cd "$1" && printf "a\n" | batch-run -- echo two-{}' _ "$dir"

	logs=("$dir"/logs/batch-*.tsv)
	[ "${#logs[@]}" -eq 2 ]
}

@test "unknown option fails cleanly" {
	run batch-run --bogus -- echo '{}'
	[ "$status" -eq 2 ]
	case "$output" in
	*"unknown option"*) ;;
	*) return 1 ;;
	esac
}

@test "bad jobs or delay value fails cleanly" {
	for bad in "--jobs 0" "--jobs x" "--delay -1" "--delay soon"; do
		# shellcheck disable=SC2086 # deliberate split: option + value
		run batch-run --log "$BATS_TEST_TMPDIR/x.tsv" $bad -- echo '{}'
		[ "$status" -eq 2 ] || {
			echo "bad: $bad"
			return 1
		}
	done
}

@test "missing parallel fails cleanly" {
	empty="$BATS_TEST_TMPDIR/empty"
	mkdir -p "$empty"
	run env PATH="$empty" "$BASH" "$BATCH" --log "$BATS_TEST_TMPDIR/b.tsv" -- echo '{}'

	[ "$status" -eq 2 ]
	case "$output" in
	*"missing required tool: GNU parallel"*) ;;
	*) return 1 ;;
	esac
}

@test "interrupted batch resumes without repeating" {
	needs_parallel
	command -v setsid >/dev/null 2>&1 || skip "setsid not installed"
	log="$BATS_TEST_TMPDIR/batch.tsv"
	pidfile="$BATS_TEST_TMPDIR/pid"
	# Two jobs finish immediately; the rest block, so the interrupt always
	# lands after some work but before the batch can drain.
	(
		printf '%s\n' $(seq 1 12) | setsid "$BASH" -c '
			printf "%s" "$$" >"$1"
			exec batch-run --log "$2" --jobs 2 -- "case {} in 1|2) sleep 0.1;; *) sleep 30;; esac; echo done-{}"
		' _ "$pidfile" "$log" >/dev/null 2>&1
	) &
	launcher=$!

	deadline=$((SECONDS + 15))
	while [ "$(joblog_rows "$log")" -lt 2 ] && kill -0 "$launcher" 2>/dev/null &&
		[ "$SECONDS" -lt "$deadline" ]; do
		sleep 0.02
	done
	[ "$(joblog_rows "$log")" -ge 2 ] || {
		kill -KILL "$launcher" 2>/dev/null || true
		return 1
	}
	[ -s "$pidfile" ] || return 1

	kill -INT -"$(cat "$pidfile")" || true
	deadline=$((SECONDS + 10))
	while kill -0 "$launcher" 2>/dev/null && [ "$SECONDS" -lt "$deadline" ]; do
		sleep 0.05
	done
	kill -KILL -"$(cat "$pidfile")" 2>/dev/null || true
	wait "$launcher" 2>/dev/null || true
	done_before=$(joblog_rows "$log")
	[ "$done_before" -gt 0 ] && [ "$done_before" -lt 12 ] || return 1

	run bash -c 'printf "%s\n" {1..12} | batch-run --log "$1" --jobs 6 -- "sleep 0.4; echo done-{}"' _ "$log"
	[ "$status" -eq 0 ]
	ok=$(awk -F'\t' '$1 ~ /^[0-9]+$/ && $7 == 0 { n++ } END { print n + 0 }' "$log")
	[ "$ok" -eq 12 ]
}

@test "shards partition the stream exactly once" {
	needs_parallel
	seen="$BATS_TEST_TMPDIR/seen"
	: >"$seen"
	for n in 1 2 3; do
		run_shard "$n/3" "$BATS_TEST_TMPDIR/s$n.tsv"
		[ "$status" -eq 0 ] || return 1
		shard_outputs >>"$seen"
	done

	expected="$BATS_TEST_TMPDIR/expected"
	for item in "${ITEMS[@]}"; do
		echo "got-$item"
	done | sort >"$expected"
	sort "$seen" >"$seen.sorted"
	diff -u "$expected" "$seen.sorted"
}

@test "shard is stable across runs and orders" {
	needs_parallel
	first="$BATS_TEST_TMPDIR/a.tsv"
	run_shard "1/4" "$first"
	[ "$status" -eq 0 ]
	want=$(shard_outputs)

	reversed=()
	for ((i = ${#ITEMS[@]} - 1; i >= 0; i--)); do
		reversed+=("${ITEMS[i]}")
	done
	run bash -c 'shard=$1; log=$2; shift 2
		printf "%s\n" "$@" | batch-run --shard "$shard" --log "$log" -- echo got-{}' \
		_ "1/4" "$BATS_TEST_TMPDIR/b.tsv" "${reversed[@]}"
	[ "$status" -eq 0 ]
	[ "$(shard_outputs)" = "$want" ]
}

@test "bare shard number means a day of 31" {
	needs_parallel
	run_shard 5 "$BATS_TEST_TMPDIR/a.tsv"
	[ "$status" -eq 0 ]
	a=$(shard_outputs)
	run_shard "5/31" "$BATS_TEST_TMPDIR/b.tsv"
	[ "$status" -eq 0 ]
	[ "$(shard_outputs)" = "$a" ]
}

@test "shard works with NUL-separated items" {
	needs_parallel
	seen="$BATS_TEST_TMPDIR/seen"
	: >"$seen"
	for n in 1 2; do
		run bash -c 'shard=$1; log=$2; shift 2
			printf "%s\0" "$@" | batch-run --shard "$shard" --log "$log" -- echo got-{}' \
			_ "$n/2" "$BATS_TEST_TMPDIR/n$n.tsv" "${ITEMS[@]}"
		[ "$status" -eq 0 ] || return 1
		shard_outputs >>"$seen"
	done

	expected="$BATS_TEST_TMPDIR/expected"
	for item in "${ITEMS[@]}"; do
		echo "got-$item"
	done | sort >"$expected"
	sort "$seen" >"$seen.sorted"
	diff -u "$expected" "$seen.sorted"
}

@test "shard resumes its own items" {
	needs_parallel
	log="$BATS_TEST_TMPDIR/s.tsv"
	run_shard "1/2" "$log"
	[ "$status" -eq 0 ]
	run_shard "1/2" "$log"
	[ "$status" -eq 0 ]

	[ -z "$(shard_outputs)" ] # every item of the shard already ran
	skipped=$(printf '%s\n' "$output" | sed -n 's/.*, \([0-9][0-9]*\) skipped.*/\1/p')
	[ "$skipped" -eq "$(joblog_rows "$log")" ]
}

@test "invalid shard fails cleanly" {
	needs_parallel
	for shard in "5/3" abc "0/4" "1/0" "/4" "" "3/"; do
		run batch-run --shard "$shard" --log "$BATS_TEST_TMPDIR/v.tsv" -- echo '{}'
		[ "$status" -eq 2 ] || {
			echo "shard: $shard"
			return 1
		}
		case "$output" in
		*"invalid shard"*) ;;
		*)
			echo "shard: $shard"
			return 1
			;;
		esac
	done
}

@test "shard without value fails cleanly" {
	run batch-run --shard -- echo '{}'
	[ "$status" -eq 2 ]
	case "$output" in
	*"needs a value"*) ;;
	*) return 1 ;;
	esac
}

@test "shard of empty stdin is a clean no-op" {
	needs_parallel
	run bash -c 'printf "" | batch-run --shard 1/2 --log "$1" -- echo got-{}' _ "$BATS_TEST_TMPDIR/v.tsv"

	[ "$status" -eq 0 ]
	case "$output" in
	*"0 items"*) ;;
	*) return 1 ;;
	esac
}
