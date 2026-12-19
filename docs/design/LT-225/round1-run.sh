#!/bin/bash
# usage: run.sh <root> <seeds> <arm...>   (arms: round 1a; 1b added if condition holds unless NO1B=1)
set -e
ROOT=$1; SEEDS=$2; shift 2
ARMS=("$@")
REPO=/Users/valentin/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-225
HERE=/private/tmp/claude-501/s/359694546454/scratchpad/lt225
cd "$REPO"
mkdir -p "$ROOT"
{ echo "uptime start: $(uptime)"; } > "$ROOT/summary.txt"
LOAD=$(uptime | sed 's/.*load averages*: *//' | awk '{gsub(",","",$1); print int($1)}')
JOBS=4; [ "$LOAD" -ge 8 ] && JOBS=3
echo "jobs=$JOBS (load1 int $LOAD)" >> "$ROOT/summary.txt"
T0=$(date +%s)
run_arm() { # arm k N
  local arm=$1 k=$2 n=$3
  local s0=$(date +%s)
  /usr/bin/time -p python3 tools/balance/balance.py "$arm" --seeds=$SEEDS --jobs=$JOBS --work="$ROOT/$arm" --out="$ROOT/$arm.report.md" > "$ROOT/$arm.out" 2> "$ROOT/$arm.time" || RC=$?
  RC=${RC:-0}
  if [ "$RC" != 0 ]; then
    # re-run every short/failed strategy alone
    for s in mundane occult mixed madness demolition battery resonator gate circle light; do
      L="$ROOT/$arm/logs/$arm.$s.log"
      c=$(grep -c '^RUN ' "$L" 2>/dev/null || true)
      if [ "${c:-0}" != "$SEEDS" ]; then
        echo "RERUN $arm/$s (had ${c:-0} RUN lines)" | tee -a "$ROOT/summary.txt"
        python3 tools/balance/balance.py "$arm" --seeds=$SEEDS --jobs=1 --strategies=$s --work="$ROOT/$arm.re.$s" --out="$ROOT/$arm.re.$s.report.md" > "$ROOT/$arm.re.$s.out" 2>&1
      fi
    done
    RC=0
  fi
  python3 "$HERE/analyze.py" "$ROOT" $SEEDS "$arm" > "$ROOT/$arm.stats" # fails (set -e) on a short cell
  { echo "### $arm  time -p: $(tr '\n' ' ' < "$ROOT/$arm.time")"; cat "$ROOT/$arm.stats"; } >> "$ROOT/summary.txt"
  echo "arm $k/$n $arm done, arm $(( $(date +%s)-s0 ))s, total $(( $(date +%s)-T0 ))s, load $(uptime | sed 's/.*load averages*: *//')" | tee -a "$ROOT/progress.txt"
}
N=${#ARMS[@]}; k=0
for a in "${ARMS[@]}"; do k=$((k+1)); RC=0; run_arm "$a" $k $N; done
if [ -z "$NO1B" ] && [[ " ${ARMS[*]} " == *" lt225_cost_x2 "* ]]; then
  COND=$(python3 "$HERE/analyze.py" "$ROOT" $SEEDS --cond)
  echo "$COND" | tee -a "$ROOT/summary.txt"
  if [[ "$COND" == *YES ]]; then
    B=(lt225_t1_x2 lt225_t1_d2 lt225_t2_x2 lt225_t2_d2 lt225_t3_x2 lt225_t3_d2)
    k=0; for a in "${B[@]}"; do k=$((k+1)); RC=0; run_arm "$a" $k 6; done
  fi
fi
echo "total wall $(( $(date +%s)-T0 ))s" >> "$ROOT/summary.txt"
echo "uptime end: $(uptime)" >> "$ROOT/summary.txt"
echo "ALL DONE" | tee -a "$ROOT/progress.txt"
