#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
VERSION="$($GODOT_BIN --version)"
case "$VERSION" in
  4.7.2*) ;;
  *) echo "Expected Godot 4.7.2 stable; got: $VERSION" >&2; exit 2 ;;
esac

echo "Godot: $VERSION"
echo "1/5 Importing and parsing project..."
"$GODOT_BIN" --headless --editor --path "$ROOT" --quit

echo "2/5 Running P1 and P0 regression tests..."
"$GODOT_BIN" --headless --path "$ROOT" --script res://tests/run_tests.gd --quit-after 2

echo "3/5 Checking localization..."
python3 "$ROOT/tools/check_localization.py"
"$GODOT_BIN" --headless --path "$ROOT" --script res://tests/run_localization_tests.gd

echo "4/5 Running GUT unit/integration/scene tests..."
"$GODOT_BIN" --headless --path "$ROOT" -s res://addons/gut/gut_cmdln.gd -gdir=res://tests/gut -gprefix=test_ -gexit -glog=1 -gdisable_colors

echo "5/5 Loading the mission scene headlessly..."
"$GODOT_BIN" --headless --path "$ROOT" --quit-after 3

echo "Project checks passed."
