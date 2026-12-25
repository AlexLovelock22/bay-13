#!/bin/bash
# Checks a packaged game before anybody gets it: that it starts, finds everything it needs, and can run a match that's played on.
#   tools/check_game.sh <Godot> <folder with Bay13.exe in it>
godot=$1; game=$2; port=8479; fine=yes
wrong() { echo "CHECK FAILED: $1"; fine=no; }

# A short wait in the queue, or the server would be stopped before the match had started
timeout 60 "$game/Bay13.exe" --headless -- --serve --until-empty --port=$port --fill=2 --wait=3 > server.log 2>&1 &
timeout 25 "$game/Bay13.exe" --headless > game.log 2>&1 &
sleep 10
"$godot" --headless --path . --script res://tools/check_server.gd -- 127.0.0.1:$port > join.log 2>&1
grep "CHECK" join.log
wait
grep -q "CHECK PASSED" join.log || wrong "couldn't stay in a match on it"
for log in game server; do
	grep -iE "SCRIPT ERROR|Failed loading|Cannot open|Can't open|No loader found|missing or damaged|crashed" $log.log | sort | uniq -c | head -20 > found.log
	if [ -s found.log ]; then cat found.log; wrong "the $log had errors"; fi
done
test $fine = yes && echo "CHECK PASSED: the packaged game runs"
