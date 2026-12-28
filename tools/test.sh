#!/usr/bin/env bash
# Imports the project, then runs the GUT suite headless. Extra args go to GUT.
# Exit code is GUT's exit code, or 1 if GUT skipped a script, ran nothing or hung,
# or if a test asserts nothing.
# TEST_TIMEOUT is how many seconds GUT may run before it is killed (default 900).
set -u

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

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
# GUT never quits if it rejects its pre-run hook (wrong path or base class), so limit the run.
limit="${TEST_TIMEOUT:-900}"
timeout -k 10 "$limit" "$godot" --headless --fixed-fps 120 -s --path game addons/gut/gut_cmdln.gd -gexit "$@" "${extra[@]}" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

# 124: timeout stopped it; 137: it had to be killed outright.
if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then
	echo "error: GUT was still running after $limit s and was killed. If it printed \"the run was aborted\"," >&2
	echo "check pre_run_script in game/.gutconfig.json and that the hook extends GutHookScript." >&2
	echo "If the suite is just slow, set TEST_TIMEOUT to more seconds." >&2
	exit 1
fi

# GUT exits 0 when it skips a script that does not compile, so check for that.
if [ "$status" -eq 0 ] && grep -qE 'Ignoring script|Nothing was run' "$log"; then
	echo "error: GUT skipped a test script or ran nothing (see output above)" >&2
	exit 1
fi

# GUT also exits 0 when a test makes no assertion; it only marks the test "[Risky]".
if [ "$status" -eq 0 ] && grep -qE '\[Risky\].*[Dd]id not assert' "$log"; then
	echo "error: a test asserts nothing (see output above)" >&2
	exit 1
fi
exit "$status"
