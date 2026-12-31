#!/usr/bin/env bash
# The map's command line: check, fit, report, draw and lay. See game/src/tools/map_cli.gd.
# Exit code 1 when a check fails, the command cannot be carried out, or the script itself has an error.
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

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

# New scripts are only known by their class names after an import.
if ! "$godot" --headless --path game --import >"$log" 2>&1; then
	cat "$log" >&2
	exit 1
fi

# No -d, for the reason given in tools/test.sh.
"$godot" --headless --no-header --path game -s res://src/tools/map_cli.gd -- "$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

# A script error ends only the function it is in, so a check with one could pass for having found nothing.
if [ "$status" -eq 0 ] && grep -q 'SCRIPT ERROR' "$log"; then
	echo "error: the script had an error (see output above), so its results do not count" >&2
	exit 1
fi
exit "$status"
