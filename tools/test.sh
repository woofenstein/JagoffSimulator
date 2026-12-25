#!/usr/bin/env bash
# Imports the project, then runs the GUT suite headless. Extra args go to GUT.
# Exit code is GUT's exit code.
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
"$godot" --headless --fixed-fps 120 -s --path game addons/gut/gut_cmdln.gd -gexit "$@" "${extra[@]}" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

# GUT exits 0 when it skips a script that does not compile, so check for that.
if [ "$status" -eq 0 ] && grep -qE 'Ignoring script|Nothing was run' "$log"; then
	echo "error: GUT skipped a test script or ran nothing (see output above)" >&2
	exit 1
fi
exit "$status"
