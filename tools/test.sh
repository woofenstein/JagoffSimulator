#!/usr/bin/env bash
# Imports the project, then runs the GUT suite headless. Extra args go to GUT.
# Exit code is GUT's exit code, or 1 if GUT skipped a script, ran nothing or hung,
# or if a test asserts nothing.
# --jobs N runs every test script, in N headless Godots at the same time, and takes no GUT
# args. Exit code is 1 if any part fails in any of those ways, or does not finish its scripts.
# TEST_TIMEOUT is how many seconds one GUT may run before it is killed (default 900).
set -u

# Scripts that write to user://, which every Godot of this project shares. With --jobs they
# run one after another in one part.
writers=(test_map_build test_map_data test_map_drawing test_map_street_file test_tunables test_ui)

# Roughly how many seconds each slow script takes, used by --jobs to share the scripts out,
# longest first. A script that is not listed still runs, and counts as unlisted_seconds.
declare -A seconds=(
	[test_vehicle_impacts]=96 [test_map_checks]=79 [test_map_warp]=71 [test_map_streets]=230
	[test_map_roads]=62 [test_map_street_file]=50 [test_map_round2]=32 [test_main_scene]=29 [test_pedestrian]=25
	[test_knockdown]=23 [test_map_round1]=23 [test_raycast_car]=22 [test_map_heights]=22
	[test_bike]=22
	[test_vehicle_entry]=10 [test_player_on_foot]=9 [test_map_grades]=9 [test_map_drawing]=9
	[test_combat]=8 [test_hard_fall]=8 [test_map_build]=7 [test_map_data]=4
	[test_ui]=4 [test_test_area]=3 [test_camera_rig]=3 [test_tunables]=1
	[test_map_reference]=1 [test_character_rig]=1 [test_car_math]=1 [test_reaction_picker]=1
	[test_project_setup]=1 [test_measure]=1 [test_map_geo]=1 [test_map_fit]=1
	[test_error_filter]=1 [test_player_motion]=1
)
unlisted_seconds=30

jobs=0
args=()
while [ $# -gt 0 ]; do
	case "$1" in
		--jobs | --jobs=*)
			if [ "$1" = --jobs ]; then
				jobs="${2:-}"
				shift
			else
				jobs="${1#--jobs=}"
			fi
			if ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
				echo "error: --jobs takes a number of 1 or more" >&2
				exit 1
			fi
			;;
		*) args+=("$1") ;;
	esac
	shift
done
if [ "$jobs" -gt 0 ] && [ ${#args[@]} -gt 0 ]; then
	echo "error: --jobs runs the whole suite and takes no GUT arguments (got ${args[*]})" >&2
	exit 1
fi
set -- "${args[@]}"

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1

shopt -s nullglob
matches=(tools/godot/Godot_v4.7*_console.exe)
if [ ${#matches[@]} -eq 0 ]; then
	echo "error: no Godot 4.7 console executable found at tools/godot/Godot_v4.7*_console.exe" >&2
	exit 1
fi
godot="${matches[0]}"

"$godot" --headless --path game --import

# GUT hangs instead of exiting when its pre-run hook is missing or does not compile.
if ! "$godot" --headless --path game --check-only -s res://test/hooks/pre_run.gd; then
	echo "error: the GUT hook game/test/hooks/pre_run.gd is missing or does not compile" >&2
	exit 1
fi

# No -d (debugger): headless, any script error would stop at a "debug>" prompt
# that loops forever. GUT still reports and fails on errors without it.

# -gtest alone adds to the configured dirs; clearing them runs just that script.
extra=()
for arg in "$@"; do
	if [[ "$arg" == -gtest=* ]]; then
		extra=(-gdir=)
	fi
done

# GUT never quits if it rejects its pre-run hook (wrong path or base class), so limit the run.
limit="${TEST_TIMEOUT:-900}"

# Says whether a GUT run passed, from its exit status and its log, and why if it did not.
check_run() {
	local status="$1" log="$2"

	# 124: timeout stopped it; 137: it had to be killed outright.
	if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then
		echo "error: GUT was still running after $limit s and was killed. If it printed \"the run was aborted\"," >&2
		echo "check pre_run_script in game/.gutconfig.json and that the hook extends GutHookScript." >&2
		echo "If the suite is just slow, set TEST_TIMEOUT to more seconds." >&2
		return 1
	fi

	# GUT exits 0 when it skips a script that does not compile, so check for that.
	if [ "$status" -eq 0 ] && grep -qE 'Ignoring script|Nothing was run' "$log"; then
		echo "error: GUT skipped a test script or ran nothing (see output above)" >&2
		return 1
	fi

	# GUT also exits 0 when a test makes no assertion; it only marks the test "[Risky]".
	if [ "$status" -eq 0 ] && grep -qE '\[Risky\].*[Dd]id not assert' "$log"; then
		echo "error: a test asserts nothing (see output above)" >&2
		return 1
	fi
	return "$status"
}

# The figure GUT's totals give for Scripts, Tests or Asserts, or nothing when there are none.
# When a test fails, the asserts read "passed/all"; this gives all.
total_of() {
	sed -nE "/^Totals/,\$ s|^$1 +([0-9]+/)?([0-9]+)\r?$|\2|p" "$2" | tail -n 1
}

run_in_parts() {
	local dirs=() names=() loads=() counts=()
	local dir script name weight i lightest first status failed=0
	local log ran tests asserts why others took
	local all_scripts=0 all_tests=0 all_asserts=0

	# The same dirs GUT would take from its config, so that no script is left out.
	for dir in $(grep '"dirs"' game/.gutconfig.json | grep -oE 'res://[^"]+'); do
		dirs+=("game/${dir#res://}")
		if [ ! -d "game/${dir#res://}" ]; then
			echo "error: the test dir $dir in game/.gutconfig.json does not exist" >&2
			return 1
		fi
	done
	if [ ${#dirs[@]} -eq 0 ]; then
		echo "error: no test dirs found in game/.gutconfig.json" >&2
		return 1
	fi

	for ((i = 0; i < jobs; i++)); do
		names[i]=""
		loads[i]=0
		counts[i]=0
	done

	# The writers all go in the first part; then each other script, longest first, goes to the
	# part with the least to do.
	while read -r weight script; do
		name="$(basename "$script" .gd)"
		lightest=0
		if [[ " ${writers[*]} " != *" $name "* ]]; then
			for ((i = 1; i < jobs; i++)); do
				if [ "${loads[i]}" -lt "${loads[lightest]}" ]; then
					lightest=$i
				fi
			done
		fi
		names[lightest]+="${names[lightest]:+,}res://${script#game/}"
		loads[lightest]=$((loads[lightest] + weight))
		counts[lightest]=$((counts[lightest] + 1))
	done < <(
		find "${dirs[@]}" -name 'test_*.gd' | while read -r script; do
			name="$(basename "$script" .gd)"
			# A writer sorts first, so that it is counted before the rest are shared out.
			first=1
			[[ " ${writers[*]} " == *" $name "* ]] && first=0
			echo "$first ${seconds[$name]:-$unlisted_seconds} $script"
		done | sort -k1,1n -k2,2nr -k3 | cut -d' ' -f2-
	)

	# Not local: the EXIT trap reads them after this has returned.
	if [[ "${counts[*]}" != *[1-9]* ]]; then
		echo "error: no test scripts found in ${dirs[*]}" >&2
		return 1
	fi

	work="$(mktemp -d)"
	pids=()
	trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$work"' EXIT
	trap 'exit 130' INT TERM

	for ((i = 0; i < jobs; i++)); do
		[ "${counts[i]}" -gt 0 ] || continue
		# -gdir= keeps the configured dirs out. Each Godot gets its own engine log: by default
		# they would all write and rotate the one in user://.
		timeout -k 10 "$limit" "$godot" --headless --fixed-fps 120 --log-file "$work/engine$i.log" \
			-s --path game addons/gut/gut_cmdln.gd -gexit -gdir= "-gtest=${names[i]}" >"$work/part$i.log" 2>&1 &
		pids[i]=$!
		echo "part $((i + 1)) of $jobs started: ${counts[i]} scripts: $(echo "${names[i]}" | sed -E 's|res://test/[^,]*/||g; s|\.gd||g; s|,| |g')"
	done

	for i in "${!pids[@]}"; do
		wait "${pids[i]}"
		status=$?
		log="$work/part$i.log"
		ran="$(total_of Scripts "$log")"
		tests="$(total_of Tests "$log")"
		asserts="$(total_of Asserts "$log")"
		why="$(check_run "$status" "$log" 2>&1)"
		status=$?
		# A Godot that quits or dies partway may exit 0: it must still have reported every script.
		# (GUT counts an inner test class as one more script, so more than handed in is fine.)
		if [ "$status" -eq 0 ] && { [ "${ran:-0}" -lt "${counts[i]}" ] || [ "${tests:-0}" -eq 0 ] || [ -z "$asserts" ]; }; then
			why="error: GUT did not report totals for all ${counts[i]} scripts"
			status=1
		fi
		if [ "$status" -ne 0 ]; then
			failed=1
			echo "===== part $((i + 1)) of $jobs FAILED (exit $status) ====="
			cat "$log"
			[ -n "$why" ] && echo "$why" >&2
		fi
		# The other counts GUT gives only when there are some.
		others="$(sed -nE '/^Totals/,$ s/^(Errors|Warnings|Deprecated|Risky\/Pending|Orphans) +([0-9]+)\r?$/, \2 \1/p' "$log" | tr -d '\n')"
		# How long its tests ran, so that the seconds above can be kept true.
		took="$(sed -nE '/^Totals/,$ s/^Time +([0-9]+)(\.[0-9]+)?s\r?$/, \1 s/p' "$log" | tail -n 1)"
		echo "part $((i + 1)) of $jobs: $([ "$status" -eq 0 ] && echo passed || echo FAILED): ${ran:-no} scripts of ${counts[i]}, ${tests:-no} tests, ${asserts:-no} asserts$others$took"
		all_scripts=$((all_scripts + ${ran:-0}))
		all_tests=$((all_tests + ${tests:-0}))
		all_asserts=$((all_asserts + ${asserts:-0}))
	done

	echo "all parts: $all_scripts scripts, $all_tests tests, $all_asserts asserts"
	if [ "$failed" -ne 0 ]; then
		echo "error: at least one part failed (see output above)" >&2
	fi
	return "$failed"
}

if [ "$jobs" -gt 0 ]; then
	run_in_parts
	exit
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
timeout -k 10 "$limit" "$godot" --headless --fixed-fps 120 -s --path game addons/gut/gut_cmdln.gd -gexit "$@" "${extra[@]}" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

check_run "$status" "$log"
exit
