#!/bin/bash
# retrace one part with its own spec.json; the previous result is kept in <part>/old
cd "$(dirname "$0")/$1" || exit 1
H=~/.claude/skills/art-studio/helpers; mkdir -p old; cp paint.py figure.png old/
uv run -q --no-project --with contourpy --with scipy --with pillow --with numpy python $H/trace.py spec.json paint.py > trace.log || { echo "$1 TRACE FAIL"; exit 0; }
cd ..; echo "$(stat -f %z "$1/paint.py") $(bash b.sh "$1")"
