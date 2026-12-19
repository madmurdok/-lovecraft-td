#!/bin/bash
# usage: run2.sh <root> <seeds> [dry]
set -e
ROOT=$1; SEEDS=$2
REPO=/Users/valentin/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-225
HERE=/private/tmp/claude-501/s/359694546454/scratchpad/lt225
cd "$REPO"
mkdir -p "$ROOT"
{ echo "uptime start: $(uptime)"; } > "$ROOT/summary.txt"
LOAD=$(uptime | sed 's/.*load averages*: *//' | awk '{gsub(",","",$1); print int($1)}')
JOBS=4; [ "$LOAD" -ge 8 ] && JOBS=3
echo "jobs=$JOBS (load1 int $LOAD)" >> "$ROOT/summary.txt"
T0=$(date +%s)
run_arm() { # arm
  local arm=$1; local s0=$(date +%s); RC=0
  /usr/bin/time -p python3 tools/balance/balance.py "$arm" --seeds=$SEEDS --jobs=$JOBS --work="$ROOT/$arm" --out="$ROOT/$arm.report.md" > "$ROOT/$arm.out" 2> "$ROOT/$arm.time" || RC=$?
  if [ "$RC" != 0 ]; then
    for s in mundane occult mixed madness demolition battery resonator gate circle light; do
      L="$ROOT/$arm/logs/$arm.$s.log"
      c=$(grep -c '^RUN ' "$L" 2>/dev/null || true)
      if [ "${c:-0}" != "$SEEDS" ]; then
        echo "RERUN $arm/$s (had ${c:-0} RUN lines)" | tee -a "$ROOT/summary.txt"
        python3 tools/balance/balance.py "$arm" --seeds=$SEEDS --jobs=1 --strategies=$s --work="$ROOT/$arm.re.$s" --out="$ROOT/$arm.re.$s.report.md" > "$ROOT/$arm.re.$s.out" 2>&1
      fi
    done
  fi
  python3 "$HERE/analyze2.py" "$ROOT" $SEEDS "$arm" > "$ROOT/$arm.stats"
  V=$(python3 "$HERE/analyze2.py" "$ROOT" $SEEDS --verdict "$arm")
  { echo "### $arm  time -p: $(tr '\n' ' ' < "$ROOT/$arm.time")"; echo "VERDICT $V"; cat "$ROOT/$arm.stats"; } >> "$ROOT/summary.txt"
  echo "arm $arm done, $(( $(date +%s)-s0 ))s, total $(( $(date +%s)-T0 ))s, verdict $V, load $(uptime | sed 's/.*load averages*: *//')" | tee -a "$ROOT/progress.txt"
  VERD=${V%% *}
}
if [ "$3" = dry ]; then run_arm lt225_cost_d4; echo "uptime end: $(uptime)" >> "$ROOT/summary.txt"; exit 0; fi
run_arm lt225_cost_d4
COSTF=none; GOLD=300
if [ "$VERD" != HARD ]; then
  # bisect between /4 (not too hard) and /2 (too hard)
  OK=25; OKARM=lt225_cost_d4
  declare -a NEXT_OKHARD
  run_arm lt225_cost_35   # geometric mean of 0.25 and 0.5
  if [ "$VERD" = HARD ]; then OK=25; NEXT=lt225_cost_30   # between 0.35 (hard) and 0.25
  else OK=35; NEXT=lt225_cost_42; fi                         # between 0.35 (ok) and 0.5 (hard)
  if [ "$VERD" = HARD ] || [ "$VERD" = EASY ]; then
    run_arm $NEXT
    if [ "$VERD" != HARD ]; then OK=${NEXT##*_}; fi
  fi
  COSTF=0.$OK
  echo "CHOSEN cost factor $COSTF" >> "$ROOT/summary.txt"
else
  echo "cost_d4 still too hard: costs alone cannot close the gap" >> "$ROOT/summary.txt"
  COSTF=0.25
  run_arm lt225_gold_x4
  GOLD=1200
  if [ "$VERD" != HARD ]; then
    run_arm lt225_gold_850
    if [ "$VERD" = HARD ]; then run_arm lt225_gold_1000; if [ "$VERD" != HARD ]; then GOLD=1000; fi
    else GOLD=850; run_arm lt225_gold_700; if [ "$VERD" != HARD ]; then GOLD=700; fi; fi
  fi
  echo "CHOSEN gold $GOLD with cost factor $COSTF" >> "$ROOT/summary.txt"
fi
python3 "$HERE/genpick.py" $COSTF $GOLD | tee -a "$ROOT/summary.txt"
python3 tools/balance/balance.py lt225_pick --check > /dev/null
run_arm lt225_pick
echo "total wall $(( $(date +%s)-T0 ))s" >> "$ROOT/summary.txt"
echo "uptime end: $(uptime)" >> "$ROOT/summary.txt"
echo "ALL DONE" | tee -a "$ROOT/progress.txt"
