#!/usr/bin/env python3
"""LT-225 round-1 analysis. usage: analyze.py <root> <seeds> arm [arm...]   (summary to stdout)
       analyze.py <root> <seeds> --cond            (prints YES/NO: round 1b condition)"""
import glob, json, os, sys, statistics as st
ROOT, SEEDS = sys.argv[1], int(sys.argv[2])
REPO = "/Users/valentin/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-225"
STR = json.load(open(REPO + "/tools/bot/strategies.json"))["strategies"]
OWN = {}
for s in STR:
    own = [t for t in s["cycle"] if t != "rifleman"]
    OWN[s["name"]] = own[0]
ROOMS = json.load(open(REPO + "/tools/balance/maps/rooms_v1.rooms.json"))["rooms"]
OPENER = {}
for rid, r in ROOMS.items():
    for o in r.get("opens", []):
        OPENER[o] = rid

def runs_of(arm, strat):
    cands = [f"{ROOT}/{arm}/logs/{arm}.{strat}.log"] + sorted(glob.glob(f"{ROOT}/{arm}.re.{strat}*/logs/{arm}.{strat}.log"))
    for p in cands:
        if not os.path.exists(p): continue
        rs = [json.loads(l[4:]) for l in open(p) if l.startswith("RUN ")]
        if len(rs) == SEEDS: return rs
    raise SystemExit(f"short or missing cell {arm}/{strat}")

def end(r):
    ws = r.get("waves_survived")
    return None if ws is None else (ws if r["outcome"] == "won" else ws + 1)

def med(x): return st.median(x) if x else None
def f1(x): return "-" if x is None else f"{x:.1f}"

def arm_stats(arm):
    per, allr = {}, []
    for s in OWN:
        per[s] = runs_of(arm, s); allr += per[s]
    rooms_on = all(isinstance(r.get("rooms"), dict) for r in allr)
    ends = [end(r) for r in allr]
    d = dict(arm=arm, n=len(allr), rooms_on=rooms_on,
        won=sum(r["outcome"] == "won" for r in allr),
        lost=sum(r["outcome"] != "won" for r in allr),
        m1_mean=st.mean(ends), m1_med=med(ends),
        strat_med={s: med([end(r) for r in per[s]]) for s in per},
        hp_mean=st.mean(r["lighthouse_hp"] for r in allr),
        m3=sum(1 for r in allr if r["outcome"] != "won" and end(r) <= 10),
        m3_waves=sorted({end(r) for r in allr if r["outcome"] != "won" and end(r) <= 10}))
    if rooms_on:
        m2 = {}
        for s, rs in per.items():
            t = OWN[s]; op = OPENER.get("tower:" + t)
            n = sum(1 for r in rs if r["unlocks_used"].get("tower:" + t, 0) >= 1)
            days = [r["rooms"][op] for r in rs if op in r["rooms"]]
            m2[s] = (n, t, op, med(days), sum(1 for r in rs if op in r["rooms"]))
        d["m2"] = m2
        d["rooms_built"] = st.mean(len(r["rooms"]) for r in allr)
        d["room_gold"] = st.mean(r["room_gold"] for r in allr)
        d["locked_waits"] = st.mean(r["locked_waits"] for r in allr)
        d["gold_left"] = st.mean(r["gold"] for r in allr)
        days = {}
        for r in allr:
            for k, v in r["rooms"].items(): days.setdefault(k, []).append(v)
        d["room_days"] = {k: (len(v), med(v)) for k, v in sorted(days.items(), key=lambda kv: (med(kv[1]), kv[0]))}
        d["full12_by10"] = {}
        for s, rs in per.items():
            full = sum(1 for r in rs if len(r["rooms"]) >= 12 and max(r["rooms"].values()) <= 10)
            d["full12_by10"][s] = full
        d["rifle_builds"] = st.mean(r["unlocks_used"].get("tower:rifleman", 0) for r in allr)
    else:
        d["gold_left"] = st.mean(r["gold"] for r in allr)
    return d

def show(d):
    o = [f"## {d['arm']}  (n={d['n']}, lost {d['lost']}/{d['n']}, won {d['won']})",
         f"M1 wave reached pooled mean/median {d['m1_mean']:.2f}/{d['m1_med']:.1f}; HP left mean {d['hp_mean']:.1f}; M3 early losses (waves<=10) {d['m3']} {d['m3_waves']}",
         "per-strategy median wave: " + " ".join(f"{s}={f1(v)}" for s, v in d["strat_med"].items())]
    if d["rooms_on"]:
        o.append("M2 own tower runs/20 (opening-room day median, built-by runs): " + "; ".join(
            f"{s}:{n}/{SEEDS} {t} room={op} d{f1(dm)} ({nb})" for s, (n, t, op, dm, nb) in d["m2"].items()))
        o.append(f"rooms built mean {d['rooms_built']:.1f}; room gold {d['room_gold']:.1f}; locked waits {d['locked_waits']:.1f}; gold left {d['gold_left']:.1f}; rifleman builds/run {d['rifle_builds']:.1f}")
        o.append("room (runs/N, median day): " + ", ".join(f"{k} {n}/{d['n']} d{f1(m)}" for k, (n, m) in d["room_days"].items()))
        o.append("full 12 rooms by day 10 (runs per strategy): " + " ".join(f"{s}={v}" for s, v in d["full12_by10"].items()))
    else:
        o.append(f"rooms off; gold left {d['gold_left']:.1f}")
    return "\n".join(o)

if sys.argv[3] == "--verdict":
    d = arm_stats(sys.argv[4])
    hard = d["m1_mean"] < 15.25 or min(d["strat_med"].values()) <= 12 or d["m3"] > 0
    t3 = [d["full12_by10"][s] for s in ("battery","resonator","gate","circle")]
    easy = d["m1_mean"] >= 16.25 or all(x >= SEEDS/2 for x in t3)
    m2ok = all(v[0] >= SEEDS/2 for v in d["m2"].values())
    print("HARD" if hard else ("EASY" if easy else ("BAND" if m2ok else "BAND-M2FAIL")), f"M1={d['m1_mean']:.2f}")
elif sys.argv[3] == "--cond":
    a, b = arm_stats("lt225_cost_x2"), arm_stats("lt225_cost_d2")
    dm = abs(a["m1_mean"] - b["m1_mean"])
    dm2 = max(abs(a["m2"][s][0] - b["m2"][s][0]) for s in a["m2"])
    print(f"cond: dM1={dm:.2f} maxdM2={dm2} -> " + ("YES" if dm > 1.0 or dm2 >= 5 else "NO"))
else:
    for arm in sys.argv[3:]:
        print(show(arm_stats(arm))); print()
