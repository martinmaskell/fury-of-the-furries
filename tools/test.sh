#!/bin/sh
# Runs the game's tests.  usage: sh tools/test.sh <absolute screenshot folder>   (from the project root, about a minute)
S="$1"; G=tools/godot/Godot_v4.8-stable_win64_console.exe; mkdir -p "$S/m1" "$S/m2" "$S/m3" "$S/play" "$S/tour"; rm -f "$S"/sv*.cfg
menu() { FURY_NO_SCENES=1 FURY_SAVE="$S/sv$1.cfg" timeout 55 $G --path game --resolution $2 -s tests/menu.gd -- "$S/m$1" $3 > "$S/m$1.log" 2>&1; { echo "== menu $2 $3"; grep -E 'FAIL|PASS|SCRIPT|Parse' "$S/m$1.log"; } > "$S/m$1.txt"; }
pads() { FURY_NO_SCENES=1 FURY_SAVE="$S/svpads.cfg" timeout 55 $G --path game --resolution 1280x720 -s tests/pads.gd -- "$S" > "$S/pads.log" 2>&1; { echo "== controllers"; grep -E 'FAIL|PASS|SCRIPT|Parse' "$S/pads.log" || echo "FAIL controllers: no result"; } > "$S/pads.txt"; }
play() { FURY_SAVE="$S/svp$1$2.cfg" timeout 55 $G --path game --resolution 1280x720 -s tests/play.gd -- "$S/play" $1 $2 > "$S/p$1$2.log" 2>&1; grep -E 'PLAY|SCRIPT|Parse|   at' "$S/p$1$2.log" > "$S/p$1$2.txt" || echo "PLAY FAIL $1 $2: no result" > "$S/p$1$2.txt"; }
tour() { k=$1; shift; FURY_SAVE="$S/svt$k.cfg" FURY_NO_SCENES=1 timeout 75 $G --path game --resolution 1280x720 -s tests/levels.gd -- "$S/tour" "$@" > "$S/t$k.log" 2>&1; grep -E 'LEVELS|SCRIPT|Parse|   at' "$S/t$k.log" > "$S/t$k.txt" || echo "LEVELS FAIL $*" > "$S/t$k.txt"; }
# usage: sh tools/test.sh <folder> [menu|play|levels]    one part, or all three one after another
part=${2:-all}; rm -f "$S"/*.txt
case $part in menu|all) menu 1 1600x900 & menu 2 1720x720 pad & menu 3 1024x768 & pads & play finish & play finish pad & wait;; esac
case $part in play|all) play world & play tower & play ending pad & wait; play late & play fall & play over & play hurt & play switch & play bonus & play switch pad & wait;; esac
case $part in levels|all) tour 1 1 2 3 4 5 & tour 2 6 7 8 9 10 & tour 3 100 101 102 103 104 105 & tour 4 106 107 108 109 200 & tour 5 201 202 203 204 205 & wait;; esac
cat "$S"/*.txt
