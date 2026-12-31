#!/bin/sh
# Goes through every exit and hidden door in the game. usage: sh tools/flow.sh <absolute folder>   (from the project root)
S="$1"; mkdir -p "$S"; for k in 0 1 2 3 4 5 6 7; do FURY_SAVE="$S/flow$k.cfg" FURY_NO_SCENES=1 timeout 80 tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path game -s tests/flow.gd -- $k 8 > "$S/flow$k.log" 2>&1 & done; wait
for k in 0 1 2 3 4 5 6 7; do grep -E 'FLOW|SCRIPT|Parse|res://' "$S/flow$k.log" || echo "FLOW FAIL: part $k gave no result"; done | sort | uniq -c
