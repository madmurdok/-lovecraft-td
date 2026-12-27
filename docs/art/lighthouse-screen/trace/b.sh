#!/bin/bash
cd "$(dirname "$0")"; rm -f "$1/work.txt"
bash ~/.claude/skills/art-studio/helpers/trace_build.sh "$PWD/$1" "lighthouse $1" > "$1/build.log" 2>&1 && echo "$1 ok" || { echo "$1 FAIL"; tail -3 "$1/build.log"; }
