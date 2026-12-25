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
# No -d (debugger): headless, any script error would stop at a "debug>" prompt
# that loops forever. GUT still reports and fails on errors without it.
"$godot" --headless --fixed-fps 120 -s --path game addons/gut/gut_cmdln.gd -gexit "$@"
exit $?
