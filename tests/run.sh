#!/bin/bash
# Runs every test side by side. Usage: GODOT=/path/to/godot tests/run.sh
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
"$G" --headless --path . --import >/dev/null 2>&1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
run() { timeout 170 "$G" --headless --path . -s "$2" -- "${@:3}" >"$T/$1" 2>&1; echo $? >"$T/$1.code"; }
run unit tests/unit.gd &
run travel tests/e2e.gd --case travel --port 17700 &
run build tests/e2e.gd --case build --port 18300 &
run quest tests/e2e.gd --case quest --port 18900 &
run audit tests/e2e.gd --case audit --port 21600 &
run tower tests/e2e.gd --case tower --port 23500 &
run raid tests/e2e.gd --case raid --port 22400 &
run storm tests/e2e.gd --case storm --port 24600 &
run play tests/play.gd --port 20000 &
run sites tests/sites.gd &
run gait tests/gait.gd &
wait  # the fights run in real time, so they get the machine to themselves
run duel tests/duel.gd &
run court tests/fight.gd --who court --port 26000 &
run lair tests/fight.gd --who lair --port 26800 &
XDG_DATA_HOME="$T/home" run host tests/host.gd &
wait
bad=0
for t in unit travel build quest tower audit raid storm play sites gait duel court lair host; do
	echo "== $t"
	# the audit sends garbage on purpose, and the engine says so each time
	grep -E '^(ok|FAIL|ALL|FAILED|      )|ERROR|^ +at:' "$T/$t" | grep -vE 'ERR_INVALID_DATA|decode_variant'
	if grep -q 'SCRIPT ERROR' "$T/$t"; then bad=1; echo "!! $t hit a script error"; fi
	[ "$(cat "$T/$t.code")" = 0 ] || { bad=1; echo "!! $t exited with $(cat "$T/$t.code")"; }
done
exit $bad
