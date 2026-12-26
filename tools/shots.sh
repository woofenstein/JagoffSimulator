#!/usr/bin/env bash
# Plays one scripted scenario in a 1920x1080 window and saves PNGs (<scenario>_<nn>.png) and
# frame times (perf_<scenario>.json) to artifacts/. The scenarios are in
# game/src/tools/shot_runner.gd. `measure` opens no window: it writes artifacts/metrics.json
# (game/src/tools/measure.gd). Exit code 1 if it logged an error or did not finish.
set -u

if [ $# -ne 1 ] || [ -z "$1" ]; then
	echo "usage: bash tools/shots.sh <overview|walk|fight|drive|impact|bike|drunk|perf|roll|measure>" >&2
	exit 1
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1

shopt -s nullglob
matches=(tools/godot/Godot_v4.7*_console.exe)
if [ ${#matches[@]} -eq 0 ]; then
	echo "error: no Godot 4.7 console executable found at tools/godot/Godot_v4.7*_console.exe" >&2
	exit 1
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
options=(--resolution 1920x1080 --disable-vsync)
# A picture scenario gives up by itself after 100 s; this limit is for one that never got to run.
limit=130
if [ "$1" = measure ]; then
	# One physics tick per frame, as many frames a second as the machine can do.
	options=(--headless --fixed-fps 120)
	# `measure` has no limit of its own on the whole run, only on each wait in it: this is the one.
	limit=300
	# Out with the last run's numbers first. If this run fails or is killed, nothing is left
	# that could be taken for its result.
	rm -f artifacts/metrics.json
fi
timeout -k 10 "$limit" "${matches[0]}" --path game "${options[@]}" -- "--shots=$1" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

# Errors from before the runner started, such as a script that does not compile.
if [ "$status" -eq 0 ] && grep -qE '^(SCRIPT |USER )?ERROR:' "$log"; then
	status=1
fi
if [ "$status" -ne 0 ]; then
	echo "error: scenario $1 failed (exit code $status)" >&2
	exit 1
fi
