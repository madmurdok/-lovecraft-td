#!/bin/bash
cd "$(dirname "$0")/$1" || exit 1
H=~/.claude/skills/art-studio/helpers
for e in 0.6 0.9 1.3 1.8 2.5; do
  python3 - $e <<'P'
import json,sys
s=json.load(open('spec.json'));e=float(sys.argv[1]);s['eps']=e
for m in s['materials']: m['min_area']=int(8+(e-.6)*22)
json.dump(s,open('spec.json','w'),indent=1)
P
  uv run -q --no-project --with contourpy --with scipy --with pillow --with numpy python $H/trace.py spec.json paint.py >/dev/null || exit 1
  n=$(stat -f %z paint.py); [ $n -lt 258000 ] && break
done
rm -f work.txt
if bash $H/trace_build.sh "$PWD" "lighthouse $1" > build.log 2>&1; then echo "$1 ok eps=$e bytes=$n"; else echo "$1 FAIL eps=$e bytes=$n: $(tail -3 build.log)"; fi
