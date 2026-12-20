#!/usr/bin/env bash
# LT-219: opens the map editor (docs/design/LT-219-map-editor.md) on a saved map folder.
#
#   scripts/map-editor.sh spit_01                  # maps/spit_01
#   scripts/map-editor.sh path/to/candidate        # any folder with a map.json
#   scripts/map-editor.sh spit_01 --mute           # extra args go to the editor (agents: --mute)
#
# A bare name (no '/') means maps/<name>; a relative path is from the current directory. The
# editor saves only while the map check passes (MapCheck), into that folder's map.json and
# map_art/islands.svg. Keys are listed in the editor's panel and in tools/editor/map_editor.gd.
#
# Env:
#   GODOT   Godot binary, default /Applications/Godot.app/Contents/MacOS/Godot.
#
# Before the launch the project is (re-)imported when .godot/global_script_class_cache.cfg is
# missing or older than any .gd file or directory of the project (as scripts/test.sh does).
#
# Exit codes: 2 when the argument is missing, the folder has no map.json or Godot is missing;
# otherwise the editor's own (2 when it cannot open the map).
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

if [ $# -lt 1 ] || [ -z "$1" ] || [ "${1#-}" != "$1" ]; then
  echo "usage: scripts/map-editor.sh <name or folder> [--mute] [editor args]" >&2
  exit 2
fi
arg="$1"
shift
repo="$(cd "$(dirname "$0")/.." && pwd)"
case "$arg" in
  */*) dir="$(cd "$arg" 2>/dev/null && pwd)" || dir="" ;;
  *) dir="$repo/maps/$arg" ;;
esac
if [ -z "$dir" ] || [ ! -f "$dir/map.json" ]; then
  echo "no map.json in ${dir:-$arg}" >&2
  exit 2
fi
if [ ! -x "$GODOT" ]; then
  echo "Godot binary not found: $GODOT (set \$GODOT)" >&2
  exit 2
fi

cd "$repo"
class_cache=.godot/global_script_class_cache.cfg
stale=""
if [ ! -f "$class_cache" ]; then
  stale="no class cache yet"
else
  newer="$(find . \( -path ./.godot -o -path ./.git -o -path ./reports -o -path ./build \) -prune \
    -o \( -name '*.gd' -o -type d \) -newer "$class_cache" -print -quit)"
  [ -n "$newer" ] && stale="$newer is newer than the class cache"
fi
if [ -n "$stale" ]; then
  echo "Importing project ($stale)..."
  "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
fi

exec "$GODOT" --path . res://tools/editor/map_editor.tscn -- --map "$dir" "$@"
