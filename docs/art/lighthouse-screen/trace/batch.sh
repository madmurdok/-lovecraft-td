#!/bin/bash
# usage: batch.sh part...   fixed/<part>.png -> trace/<part>, three at a time
cd "$(dirname "$0")" || exit 1
uv run -q --no-project --with scipy --with pillow --with numpy python - "$@" <<'P' || exit 1
import sys;sys.argv,A=[''],sys.argv[1:]
import prep_lib as pl
from PIL import Image
for k in A: pl.save(Image.open(f'../fixed/{k}.png').convert('RGBA'),k)
P
uv run -q --no-project --with scipy --with pillow --with numpy python fix.py "$@" || exit 1
printf '%s\n' "$@" | xargs -P 3 -n 1 bash one.sh
