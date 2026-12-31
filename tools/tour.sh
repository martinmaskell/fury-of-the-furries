#!/bin/sh
# Visits levels with random keys held, eight games at a time, and saves pictures. usage: sh tools/tour.sh <absolute folder> <level...>   (from the project root)
S="$1"; shift; G=tools/godot/Godot_v4.8-stable_win64_console.exe; mkdir -p "$S/tour"; rm -f "$S"/tour*.log
for k in 0 1 2 3 4 5 6 7; do n=0; l=""; for a in "$@"; do [ $((n % 8)) = $k ] && l="$l $a"; n=$((n+1)); done
 [ -n "$l" ] && { FURY_SAVE="$S/tour$k.cfg" FURY_NO_SCENES=1 timeout 280 $G --path game --resolution 1280x720 -s tests/levels.gd -- "$S/tour" $l > "$S/tour$k.log" 2>&1 & }; done; wait
grep -hE 'LEVELS|SCRIPT|Parse|res://' "$S"/tour*.log | sort | uniq -c
