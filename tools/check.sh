#!/bin/sh
# Checks every script for mistakes in a few seconds. usage: sh tools/check.sh
cd "$(dirname "$0")/.."; ok=0
for f in game/scripts/*.gd; do n=$(basename $f)
 (tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path game --check-only -s scripts/$n 2>&1 | grep -A1 "SCRIPT ERROR" | sed "/Identifier not found: Game$/,+1d" | sed "s/^/$n: /") & done; wait; echo "scripts checked"
