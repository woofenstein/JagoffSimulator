#!/usr/bin/env bash
# Runs the game in a 1280x720 window.
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1

shopt -s nullglob
matches=(tools/godot/Godot_v4.7*_console.exe)
if [ ${#matches[@]} -eq 0 ]; then
	echo "error: no Godot 4.7 console executable found at tools/godot/Godot_v4.7*_console.exe" >&2
	exit 1
fi

exec "${matches[0]}" --path game --resolution 1280x720 "$@"
