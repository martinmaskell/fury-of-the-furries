#!/bin/sh
# Compares the game rules with the original program.  usage: sh tools/verify/compare.sh <python> <work folder> <seed> <runs> <ticks> <level> [level...]
P="$1"; W="$2"; S=$3; R=$4; T=$5; shift 5; mkdir -p "$W"
one() { "$P" tools/verify/original_game.py $1 $S $R $T "$W/i$1" "$W/a$1" > "$W/l$1" 2>&1
  tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path game -s tests/trace_game.gd -- $1 "$W/i$1" "$W/b$1" >> "$W/l$1" 2>&1; }
for l in "$@"; do one $l & done; wait
for l in "$@"; do echo "== level $l"; grep -E 'Error|ERROR' "$W/l$l" | sort | uniq -c | head -5; "$P" tools/verify/diff_trace.py "$W/i$l" "$W/a$l" "$W/b$l" ${SHOW:-3}; done
