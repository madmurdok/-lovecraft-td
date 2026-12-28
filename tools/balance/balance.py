#!/usr/bin/env python3
"""Balance lab (LT-56): play bot runs on patched copies of data/ and tabulate wins/losses.

  python3 tools/balance/balance.py [variant ...|all] [--seeds=20] [--strategies=a,b]
      [--jobs=3] [--target=0.5] [--out=report.md] [--work=<dir>] [--check] [--list]

Each variant is tools/balance/variants/<name>.json (see README.md for the format). For each
variant the runner writes a patched copy of data/ under a temp dir outside the repo, then
plays tools/bot_runs.gd once per (variant, strategy) with at most --jobs Godot processes at
a time, and writes a markdown table: one row per variant, per strategy wins/losses out of
--seeds and whether the strategy meets the target (losses >= ceil(target * seeds)).
A variant's "bot" key patches a copy of tools/bot/strategies.json the same way (LT-112),
passed to the bot as --bot-strategies=<path>.

Python stdlib only. Exit codes: 0 ok, 1 a Godot run failed, 2 a bad variant/patch/argument.
"""
import concurrent.futures
import datetime
import json
import math
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DATA = os.path.join(REPO, "data")
VARIANTS = os.path.join(HERE, "variants")
## LT-182: whole data files a variant's "files" key copies over its data/ copy (map variants).
MAPS = os.path.join(HERE, "maps")
## LT-227: a "files" source may also be "maps/<name>/<file>" in the saved-map library.
LIBRARY = os.path.join(REPO, "maps")
BOT = "res://tools/bot_runs.gd"
STRATEGIES_FILE = os.path.join(REPO, "tools", "bot", "strategies.json")
## Flags the runner sets itself; a variant may not pass them.
RESERVED_FLAGS = ("--seeds=", "--data=", "--out=", "--strategies=", "--bot-strategies=")
VARIANT_KEYS = {"description", "patch", "flags", "bot", "files"}
## Optional config keys a patch may add although data/ omits them (absent = the default given
## here, which also fixes the value's type), per data file and place; "*" is any array item.
## Every other unknown key stays an error, so a typo cannot slip through (LT-111).
OPTIONAL_KEYS = {
    "waves.json": {("waves", "*"): {"hp_mult": 1.0, "speed_mult": 1.0}},
    "barricades.json": {(): {"dam_levels": 1}},
}
## The same for a variant's "bot" patch of tools/bot/strategies.json (LT-112): the optional row
## fields of the LT-101 schema, and any tower id in a row's `branches` ("*" as a key: any key,
## with a value of that type). The bot's loader still validates the patched file.
## LT-216: data files a variant's "files" may add although data/ lacks them. Since LT-256 the
## game ships data/rooms.json (rooms on); the set stays so a temp data/ without it still takes
## the lab's own copies under tools/balance/maps/. LT-256: a "files" value null drops the data
## file instead (pre_rooms: no rooms.json, the 0.32 game).
OPTIONAL_DATA_FILES = {"rooms.json"}
BOT_OPTIONAL_KEYS = {
    ("tunables",): {"shrine_night": 0},
    ("strategies", "*"): {"about": "", "prefix": [], "branches": {}, "cap_floor": 0.0,
                          "on_blocked": "skip", "fallback": "", "fallback_max": 0,
                          "buy_sanity": False},
    ("strategies", "*", "branches"): {"*": "a"},
}
## A job (one Godot process) is killed after JOB_TIMEOUT_BASE + JOB_TIMEOUT_PER_SEED * seeds
## real seconds and reported as failed (LT-101: a bot that never quits must not block the lab).
## Measured at LT-101/S2: 20-seed baseline jobs took 101-224 s real (occult slowest, 11.2 s per
## run, three jobs at a time, load 10-23), so 60 s per run is ~5x the slowest; 20 seeds -> 1320 s.
JOB_TIMEOUT_BASE = 120
JOB_TIMEOUT_PER_SEED = 60


class PatchError(Exception):
    pass



def _read(path):
    """Whole file as text, closed at once (no ResourceWarning)."""
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()

def bot_strategies():
    """The strategy names of tools/bot/strategies.json in play order (LT-101), the table the
    bot plays, so the list never drifts from the bot."""
    try:
        rows = json.loads(_read(STRATEGIES_FILE))["strategies"]
        return [r["name"] for r in rows]
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise SystemExit("balance: cannot read the strategy names from %s: %s"
                         % (STRATEGIES_FILE, e))


def _fmt(path):
    return ".".join(path) if path else "<root>"


def _select(lst, key, path):
    """Indices of the list items a patch key addresses: "3" / "-1" (index), "*" (every item),
    or "<field>=<value>" (items whose field equals value, compared as JSON text or string)."""
    if key == "*":
        if not lst:
            raise PatchError(f"{_fmt(path)}: '*' on an empty array")
        return list(range(len(lst)))
    if re.fullmatch(r"-?\d+", key):
        i = int(key)
        if not -len(lst) <= i < len(lst):
            raise PatchError(f"{_fmt(path)}[{key}]: index out of range (array has {len(lst)} items)")
        return [i % len(lst)]
    if "=" in key:
        field, want = key.split("=", 1)
        hits = [i for i, it in enumerate(lst) if isinstance(it, dict) and field in it
                and (str(it[field]) == want or json.dumps(it[field]) == want)]
        if not hits:
            raise PatchError(f"{_fmt(path)}[{key}]: no array item has {field} == {want}")
        return hits
    raise PatchError(f"{_fmt(path)}: '{key}' does not address an array item "
                     "(use an index, '*' or field=value)")


def apply_patch(target, patch, path=(), optional=None, _shape=()):
    """Deep-merges patch into target in place. An object patch on an object merges key by key,
    on an array addresses items (see _select); any other value replaces the existing one. Every
    key must already exist: a patch only changes values, never adds keys, except the optional
    keys `optional` names for that place (see OPTIONAL_KEYS; a "*" key there allows any key),
    which may be added with a value of their default's type."""
    optional = optional or {}
    if isinstance(target, dict):
        for k, v in patch.items():
            if k not in target:
                allowed = optional.get(_shape, {})
                proto = allowed.get(k, allowed.get("*"))
                if proto is None:
                    raise PatchError(f"{_fmt(path + (k,))}: no such key (have: {', '.join(target)})")
                _check_type(proto, v, path + (k,))
                target[k] = v
            elif isinstance(v, dict) and isinstance(target[k], (dict, list)):
                apply_patch(target[k], v, path + (k,), optional, _shape + (k,))
            else:
                _check_type(target[k], v, path + (k,))
                target[k] = v
    elif isinstance(target, list):
        for k, v in patch.items():
            for i in _select(target, k, path):
                p = path + (str(i),)
                if isinstance(v, dict) and isinstance(target[i], (dict, list)):
                    apply_patch(target[i], v, p, optional, _shape + ("*",))
                else:
                    _check_type(target[i], v, p)
                    target[i] = v
    else:
        raise PatchError(f"{_fmt(path)}: an object patch on a {type(target).__name__} value")


def _check_type(old, new, path):
    num = (int, float)
    same = (isinstance(old, num) and not isinstance(old, bool)
            and isinstance(new, num) and not isinstance(new, bool)) or type(old) is type(new)
    if not same:
        raise PatchError(f"{_fmt(path)}: replaces a {type(old).__name__} with a "
                         f"{type(new).__name__} ({json.dumps(new)})")


def load_variant(name):
    path = os.path.join(VARIANTS, name + ".json")
    if not os.path.isfile(path):
        raise PatchError(f"no variant file {path}")
    try:
        v = json.loads(_read(path))
    except ValueError as e:
        raise PatchError(f"{path}: not valid JSON: {e}")
    if not isinstance(v, dict):
        raise PatchError(f"{path}: top level must be an object")
    extra = set(v) - VARIANT_KEYS
    if extra:
        raise PatchError(f"{path}: unknown keys {sorted(extra)} (allowed: {sorted(VARIANT_KEYS)})")
    patch = v.get("patch", {})
    flags = v.get("flags", [])
    if not isinstance(patch, dict) or not all(isinstance(p, dict) for p in patch.values()):
        raise PatchError(f"{path}: 'patch' must map a data file name to an object")
    if not isinstance(flags, list) or not all(isinstance(f, str) for f in flags):
        raise PatchError(f"{path}: 'flags' must be a list of strings")
    for f in flags:
        if f.startswith(RESERVED_FLAGS):
            raise PatchError(f"{path}: flag {f} is set by the runner, not by a variant")
    bot = v.get("bot", {})
    if not isinstance(bot, dict):
        raise PatchError(f"{path}: 'bot' must be an object (a patch of tools/bot/strategies.json)")
    files = _check_files(path, v.get("files", {}))
    return {"name": name, "description": v.get("description", ""), "patch": patch,
            "flags": flags, "bot": bot, "files": files}


def _files_src(f):
    """LT-227: (root, path) a "files" value names: "maps/..." is the saved-map library
    (<repo>/maps/), anything else is under tools/balance/maps/."""
    if f.replace("\\", "/").startswith("maps/"):
        return LIBRARY, os.path.join(LIBRARY, f[len("maps/"):])
    return MAPS, os.path.join(MAPS, f)


def _check_files(path, files):
    """LT-182: a variant's "files" (data file name -> a JSON file under tools/balance/maps/ or maps/<name>/):
    the key must be a file in data/, the value a relative path that stays inside MAPS, exists
    and is valid JSON. Returns files; errors name the variant file."""
    if not isinstance(files, dict) or not all(
            isinstance(k, str) and (isinstance(f, str) or f is None) for k, f in files.items()):
        raise PatchError(f"{path}: 'files' must map a data file name to a path under "
                         f"tools/balance/maps/ (or null to drop it)")
    for k, f in files.items():
        if os.path.basename(k) != k or not (
                os.path.isfile(os.path.join(DATA, k)) or k in OPTIONAL_DATA_FILES):
            raise PatchError(f"{path}: files: no data file data/{k}")
        if f is None:  # LT-256: drop the data file (its patch then has no file to edit)
            continue
        if os.path.isabs(f) or ".." in f.replace("\\", "/").split("/"):
            raise PatchError(f"{path}: files.{k}: {f} must be a path inside tools/balance/maps/")
        base, joined = _files_src(f)
        root = os.path.realpath(base)
        src = os.path.realpath(joined)
        if os.path.commonpath([root, src]) != root:
            raise PatchError(f"{path}: files.{k}: {f} must be a path inside tools/balance/maps/")
        if not os.path.isfile(src):
            raise PatchError(f"{path}: files.{k}: no map file {f} in tools/balance/maps/")
        try:
            json.loads(_read(src))
        except ValueError as e:
            raise PatchError(f"{path}: files.{k}: {f} is not valid JSON: {e}")
    return files


def materialize(variant, dest):
    """Writes data/ with the variant's patch applied into dest. Errors name the variant.
    LT-182: the variant's "files" (load_variant checked them) replace their data/ copies
    first, so the patch edits the replaced file; a null source drops the file (LT-256)."""
    os.makedirs(dest)
    for f in sorted(os.listdir(DATA)):
        if f.endswith(".json"):
            shutil.copyfile(os.path.join(DATA, f), os.path.join(dest, f))
    for f, src in sorted(variant.get("files", {}).items()):
        if src is None:  # LT-256: the variant drops this data file
            if os.path.isfile(os.path.join(dest, f)):
                os.remove(os.path.join(dest, f))
            continue
        shutil.copyfile(_files_src(src)[1], os.path.join(dest, f))
    for f, p in variant["patch"].items():
        if not os.path.isfile(os.path.join(dest, f)):
            raise PatchError(f"variant {variant['name']}: no data file data/{f}")
        doc = json.loads(_read(os.path.join(dest, f)))
        try:
            apply_patch(doc, p, optional=OPTIONAL_KEYS.get(f))
        except PatchError as e:
            raise PatchError(f"variant {variant['name']}: data/{f}: {e}")
        with open(os.path.join(dest, f), "w", encoding="utf-8") as out:
            json.dump(doc, out, indent=1)
            out.write("\n")


def materialize_bot(variant, dest):
    """Writes tools/bot/strategies.json with the variant's "bot" patch applied to the file dest
    (LT-112). Strategy names may not change: the lab plays the repo file's names."""
    doc = json.loads(_read(STRATEGIES_FILE))
    names = [r.get("name") for r in doc["strategies"]]
    try:
        apply_patch(doc, variant["bot"], optional=BOT_OPTIONAL_KEYS)
    except PatchError as e:
        raise PatchError(f"variant {variant['name']}: bot: {e}")
    rows = doc.get("strategies")
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        raise PatchError(f"variant {variant['name']}: bot: strategies must be a list of objects")
    if [r.get("name") for r in rows] != names:
        raise PatchError(f"variant {variant['name']}: bot: a strategy name may not change "
                         "(the lab plays the names of tools/bot/strategies.json)")
    with open(dest, "w", encoding="utf-8") as out:
        json.dump(doc, out, indent=1)
        out.write("\n")


def godot_bin():
    g = os.environ.get("GODOT") or shutil.which("godot") \
        or "/Applications/Godot.app/Contents/MacOS/Godot"
    if not os.access(g, os.X_OK):
        raise SystemExit(f"balance: Godot binary not found: {g} (set $GODOT)")
    return g


def uptime():
    try:
        return subprocess.run(["uptime"], capture_output=True, text=True).stdout.strip()
    except OSError:
        return "?"


def run_job(godot, job, seeds, logdir):
    """One Godot process: one variant, one strategy. Returns the job with runs and times."""
    tag = f"{job['variant']}.{job['strategy']}"
    out_p, err_p = os.path.join(logdir, tag + ".log"), os.path.join(logdir, tag + ".err")
    cmd = ["/usr/bin/time", "-p", godot, "--headless", "--path", REPO, "-s", BOT, "--",
           f"--seeds={seeds}", f"--data={job['data']}", f"--strategies={job['strategy']}"] \
        + job["flags"]
    limit = JOB_TIMEOUT_BASE + JOB_TIMEOUT_PER_SEED * seeds
    with open(out_p, "w") as o, open(err_p, "w") as e:
        # Own process group, so a timeout kills Godot too, not only /usr/bin/time.
        proc = subprocess.Popen(cmd, stdout=o, stderr=e, start_new_session=True)
        try:
            rc = proc.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except OSError:
                pass
            proc.wait()
            rc = None
    err = _read(err_p)
    times = {k: float(v) for k, v in re.findall(r"^(real|user|sys) ([\d.]+)$", err, re.M)}
    runs = [json.loads(l[4:]) for l in _read(out_p).splitlines()
            if l.startswith("RUN ")]
    problem = None
    if rc is None:
        problem = f"timeout after {limit} s"
    elif rc != 0:
        problem = f"exit {rc}"
    elif len(runs) != seeds:
        problem = f"{len(runs)} RUN lines, expected {seeds}"
    return dict(job, runs=runs, times=times, problem=problem, log=out_p, err=err_p)


EARLY_SURVIVE = 0.75  # LT-68 part 1: survive the early waves in at least this share of runs


def early_waves(results):
    """Number of 'early' waves (the first half, rounded up) or None when no run carries
    waves_survived. Same rule as the 'Where runs end' table."""
    ends = [_end_wave(r) for res in results.values() for r in res["runs"]]
    ends = [e for e in ends if e is not None]
    return max(1, (max(ends) + 1) // 2) if ends else None


def cell(runs, need, early=None, early_need=0):
    """LT-68 target, two parts: (2) loses at least `need` runs; with `early` set (flare-on
    variants with waves_survived data), also (1) survives waves 1..early in >= `early_need`
    runs. Returns the cell text and whether the strategy meets the target."""
    won = sum(r["outcome"] == "won" for r in runs)
    lost = sum(r["outcome"] == "lost" for r in runs)
    other = len(runs) - won - lost
    s = f"{won}/{lost}" + (f" ({other} t/o)" if other else "")
    ok = lost >= need
    if early is not None and any("waves_survived" in r for r in runs):
        surv = sum(r.get("waves_survived", 0) >= early for r in runs)
        s += f" e{surv}"
        ok = ok and surv >= early_need
    return s + (" **yes**" if ok else " no"), ok


def _end_wave(run):
    """The wave a run ended in: a won run cleared its last wave, a lost (or timed-out) run
    ended in the wave after the ones it survived (LT-68). None without waves_survived."""
    ws = run.get("waves_survived")
    if ws is None:
        return None
    return ws if run["outcome"] == "won" else ws + 1


def waves_table(variants, strategies, results):
    """LT-68: where runs end. One row per variant; a strategy cell lists its losses per wave
    (wave 1 first, joined by '.'), then the mean waves survived. The 'all' columns sum every
    strategy: losses per wave and the share of runs that survived the first `early` waves.
    Empty when no run carries waves_survived (an old bot or a test fake)."""
    every = [r for v in variants for s in strategies for r in results[(v["name"], s)]["runs"]]
    ends = [_end_wave(r) for r in every if _end_wave(r) is not None]
    if not ends:
        return []
    nwaves = max(ends)
    early = max(1, (nwaves + 1) // 2)  # 5 waves -> the first 3 are "early"

    def per_wave(rs):
        n = [0] * nwaves
        for r in rs:
            if r["outcome"] == "lost" and _end_wave(r) is not None:
                n[_end_wave(r) - 1] += 1
        return ".".join(str(x) for x in n)

    lines = [
        "",
        f"Where runs end (LT-68): losses in wave 1..{nwaves} joined by '.', then the mean "
        f"waves survived; `early ok` = share of all runs that survived waves 1..{early}.",
        "",
        "| variant | " + " | ".join(strategies) + " | all losses by wave | early ok |",
        "|---|" + "---|" * len(strategies) + "---|---|",
    ]
    for v in variants:
        row, allr = [], []
        for s in strategies:
            rs = [r for r in results[(v["name"], s)]["runs"] if "waves_survived" in r]
            allr += rs
            mean = sum(r["waves_survived"] for r in rs) / len(rs) if rs else 0.0
            row.append(f"{per_wave(rs)} ({mean:.1f})" if rs else "?")
        ok = sum(r["waves_survived"] >= early for r in allr)
        share = f"{ok}/{len(allr)} ({100 * ok / len(allr):.0f}%)" if allr else "?"
        lines.append(f"| {v['name']} | " + " | ".join(row) + f" | {per_wave(allr)} | {share} |")
    return lines


def hp_cell(runs):
    """LT-116: 'mean/median' lighthouse HP left at run end over the runs that carry
    lighthouse_hp (old logs lack it: they are skipped, not counted as 0). '-' when none do."""
    hp = sorted(r["lighthouse_hp"] for r in runs
                if isinstance(r.get("lighthouse_hp"), (int, float)))
    if not hp:
        return "-"
    mid = len(hp) // 2
    med = hp[mid] if len(hp) % 2 else (hp[mid - 1] + hp[mid]) / 2
    return f"{sum(hp) / len(hp):.1f}/{med:.1f}"


def hp_table(variants, strategies, results):
    """LT-116: lighthouse HP left at run end, per variant x strategy, as 'mean/median'. Unlike
    won/lost it does not saturate at 0/20 or 20/20. Empty when no run carries lighthouse_hp."""
    if not any("lighthouse_hp" in r for v in variants for s in strategies
               for r in results[(v["name"], s)]["runs"]):
        return []
    lines = [
        "",
        "Lighthouse HP left at run end (LT-116): mean/median over the runs; '-' = no data "
        "(old logs). Does not saturate when every run is won or lost.",
        "",
        "| variant | " + " | ".join(strategies) + " |",
        "|---|" + "---|" * len(strategies),
    ]
    for v in variants:
        row = [hp_cell(results[(v["name"], s)]["runs"]) for s in strategies]
        lines.append(f"| {v['name']} | " + " | ".join(row) + " |")
    return lines


def _median(xs):
    xs = sorted(xs)
    mid = len(xs) // 2
    return xs[mid] if len(xs) % 2 else (xs[mid - 1] + xs[mid]) / 2


def _mean_key(runs, key):
    """Mean of a numeric run key over the runs that carry it; '-' when none do."""
    vals = [r[key] for r in runs if isinstance(r.get(key), (int, float))]
    return f"{sum(vals) / len(vals):.1f}" if vals else "-"


def rooms_table(variants, strategies, results):
    """LT-216 §3: what the bot built with rooms on. Only runs carrying `rooms` count (rooms-off
    runs have no such key); empty when none does. One row per variant x room built in any of its
    runs (`k/N dM`: runs that built it of N, median day M; sorted by median day, then id), then
    per variant the means of room gold, rooms built, locked waits, gold left, wave reached and
    one row per `unlocks_used` key."""
    def runs_of(v):
        return [r for s in strategies for r in results[(v["name"], s)]["runs"]
                if isinstance(r.get("rooms"), dict)]

    if not any(runs_of(v) for v in variants):
        return []
    lines = [
        "",
        "Rooms (LT-216): `k/N dM` = runs that built the room of the N runs with rooms on, median "
        "day M; other rows are means per run ('-' = no data).",
        "",
        "| variant | row | value |",
        "|---|---|---|",
    ]
    for v in variants:
        rs = runs_of(v)
        if not rs:
            continue
        days = {}
        for r in rs:
            for room, day in r["rooms"].items():
                days.setdefault(room, []).append(day)
        order = sorted(days, key=lambda k: (_median(days[k]), k))
        for room in order:
            med = _median(days[room])
            lines.append(f"| {v['name']} | {room} | {len(days[room])}/{len(rs)} d{med:g} |")
        built = sum(len(r["rooms"]) for r in rs) / len(rs)
        lines.append(f"| {v['name']} | rooms built | {built:.1f} |")
        lines.append(f"| {v['name']} | room gold | {_mean_key(rs, 'room_gold')} |")
        lines.append(f"| {v['name']} | locked waits | {_mean_key(rs, 'locked_waits')} |")
        lines.append(f"| {v['name']} | slot beams | {_mean_key(rs, 'slot_beams')} |")
        lines.append(f"| {v['name']} | gold left | {_mean_key(rs, 'gold')} |")
        lines.append(f"| {v['name']} | wave reached | {wave_reached_cell(rs)} |")
        keys = sorted({k for r in rs if isinstance(r.get("unlocks_used"), dict)
                       for k in r["unlocks_used"]})
        for k in keys:
            tot = sum(r["unlocks_used"].get(k, 0) for r in rs
                      if isinstance(r.get("unlocks_used"), dict))
            lines.append(f"| {v['name']} | {k} | {tot / len(rs):.1f} |")
    return lines


def front_ratio(runs, num, den):
    """LT-196 §1: pooled sum(num) / sum(den) over the runs carrying both keys, as a whole
    percent (a run with 3 kills must not weigh like one with 300). '-' when no run carries
    them or the denominator sums to 0."""
    rs = [r for r in runs if num in r and den in r]
    d = sum(r[den] for r in rs)
    if not d:
        return "-"
    return f"{100 * sum(r[num] for r in rs) / d:.0f}%"


def _front_sums(runs, num, den):
    """LT-196 §1.2: 'sum(num)/sum(den)' over the runs carrying both keys; '-' when the
    denominator sums to 0 (or no run carries them)."""
    rs = [r for r in runs if num in r and den in r]
    d = sum(r[den] for r in rs)
    return f"{sum(r[num] for r in rs)}/{d}" if d else "-"


def wave_reached_cell(runs):
    """LT-196 §1.3: 'mean/median' of the wave each run ended in (_end_wave: a won run its
    last wave, a lost or timed-out run the one after those it survived), one decimal, over the
    runs carrying waves_survived. '-' when none do."""
    ends = sorted(_end_wave(r) for r in runs if _end_wave(r) is not None)
    if not ends:
        return "-"
    mid = len(ends) // 2
    med = ends[mid] if len(ends) % 2 else (ends[mid - 1] + ends[mid]) / 2
    return f"{sum(ends) / len(ends):.1f}/{med:.1f}"


FRONT_ROWS = (
    ("centre kills", lambda rs: front_ratio(rs, "centre_kills", "tower_kills")),
    ("lit rifts", lambda rs: front_ratio(rs, "rift_lit", "rift_sites")),
    ("rift spawned/base", lambda rs: _front_sums(rs, "rift_spawned", "rift_base")),
    ("wave reached", wave_reached_cell),
)


def front_table(variants, strategies, results):
    """LT-196: two-front metrics, rows variant x {centre kills, lit rifts, rift spawned/base,
    wave reached}, columns the strategies and `all` (every strategy's runs pooled). Only
    variants whose runs carry tower_kills (a two-front map); empty when none does."""
    front = [v for v in variants
             if any("tower_kills" in r for s in strategies
                    for r in results[(v["name"], s)]["runs"])]
    if not front:
        return []
    lines = [
        "",
        "Two fronts (LT-196): `centre kills` = share of tower kills by a tower within R of the "
        "lighthouse (last tower hit gets the kill), `lit rifts` = share of rift sites lit at "
        "the freeze (both pooled over the runs), `rift spawned/base` = rift creatures spawned "
        "/ the config's total, `wave reached` = mean/median wave a run ended in; '-' = no data.",
        "",
        "| variant | metric | " + " | ".join(strategies) + " | all |",
        "|---|---|" + "---|" * len(strategies) + "---|",
    ]
    for v in front:
        per = [results[(v["name"], s)]["runs"] for s in strategies]
        pooled = [r for rs in per for r in rs]
        for label, fn in FRONT_ROWS:
            row = [fn(rs) for rs in per] + [fn(pooled)]
            lines.append(f"| {v['name']} | {label} | " + " | ".join(row) + " |")
    return lines


def madness_cell(runs):
    """LT-121: 'mean/median' seconds in madness over the runs that carry seconds.madness (old
    logs lack it: skipped, not counted as 0), then ' xN' with the summed madness_exits when
    any of those runs carries it. '-' when none carry seconds."""
    rs = [r for r in runs if isinstance(r.get("seconds"), dict)
          and isinstance(r["seconds"].get("madness"), (int, float))]
    if not rs:
        return "-"
    secs = sorted(r["seconds"]["madness"] for r in rs)
    mid = len(secs) // 2
    med = secs[mid] if len(secs) % 2 else (secs[mid - 1] + secs[mid]) / 2
    cell = f"{sum(secs) / len(secs):.1f}/{med:.1f}"
    exits = [r["madness_exits"] for r in rs if isinstance(r.get("madness_exits"), int)]
    if exits:
        cell += f" x{sum(exits)}"
    return cell


def madness_table(variants, strategies, results):
    """LT-121: seconds in madness per run, per variant x strategy, as 'mean/median xN' (N = the
    exits from madness summed over the runs). Empty when no run carries seconds."""
    if not any(isinstance(r.get("seconds"), dict) for v in variants for s in strategies
               for r in results[(v["name"], s)]["runs"]):
        return []
    lines = [
        "",
        "Seconds in madness per run (LT-121): mean/median over the runs, xN = exits from "
        "madness summed over them; '-' = no data (old logs).",
        "",
        "| variant | " + " | ".join(strategies) + " |",
        "|---|" + "---|" * len(strategies),
    ]
    for v in variants:
        row = [madness_cell(results[(v["name"], s)]["runs"]) for s in strategies]
        lines.append(f"| {v['name']} | " + " | ".join(row) + " |")
    return lines


def event_names(runs):
    """LT-139: the sim event type names the runs' `events` dicts carry, sorted by name (the bot
    lists every SimEvent.Type, zeros included; sorting keeps the row order fixed)."""
    return sorted({k for r in runs if isinstance(r.get("events"), dict) for k in r["events"]})


def event_cell(runs, name):
    """LT-139: mean count of event `name` per run over the runs that carry `events` (old logs
    lack it: skipped, not counted as 0), one decimal. '-' when none carry it."""
    rs = [r for r in runs if isinstance(r.get("events"), dict)]
    if not rs:
        return "-"
    return f"{sum(r['events'].get(name, 0) for r in rs) / len(rs):.1f}"


def events_table(variants, strategies, results):
    """LT-139: mean sim events per run, one row per variant x event type that occurs in any of
    the variant's runs (sorted by name), a column per strategy. Generic: a new SimEvent type shows
    up here with no lab edit. Empty when no run carries `events`."""
    every = [r for v in variants for s in strategies for r in results[(v["name"], s)]["runs"]]
    names = event_names(every)
    if not names:
        return []
    lines = [
        "",
        "Sim events per run (LT-139): mean count per run of each event type that occurs in the "
        "variant; '-' = no data (old logs). Sums and flags per event: `event_deltas` / "
        "`event_flags` in the RUN lines.",
        "",
        "| variant | event | " + " | ".join(strategies) + " |",
        "|---|---|" + "---|" * len(strategies),
    ]
    for v in variants:
        vruns = [r for s in strategies for r in results[(v["name"], s)]["runs"]]
        for name in names:
            if not any(isinstance(r.get("events"), dict) and r["events"].get(name, 0)
                       for r in vruns):
                continue
            row = [event_cell(results[(v["name"], s)]["runs"], name) for s in strategies]
            lines.append(f"| {v['name']} | {name} | " + " | ".join(row) + " |")
    return lines


def report(variants, strategies, results, seeds, target, meta):
    need = math.ceil(target * seeds - 1e-9)
    early = early_waves(results)
    early_need = math.ceil(EARLY_SURVIVE * seeds - 1e-9)
    lines = [
        f"# Balance lab: {meta['started']}",
        "",
        f"- commit `{meta['commit']}`, {seeds} seeds per strategy, target: loses >= "
        f"{need} of {seeds} (fraction {target:g})"
        + (f" and, flare on, survives waves 1..{early} in at least {early_need} of {seeds} "
           f"(LT-68 two-part target; `eN` = runs that survived them)" if early else "")
        + f", {meta['jobs']} Godot processes at a time",
        f"- uptime at start: `{meta['uptime_start']}`",
        f"- uptime at end: `{meta['uptime_end']}`",
        f"- wall time {meta['wall']:.0f} s; logs and patched data: `{meta['work']}`",
        "",
        "Cells: wins/losses out of " + str(seeds) + " (t/o = timeouts, neither), then whether "
        "the strategy meets the target. s/run = mean real seconds per bot run; user/real near 1 "
        "= CPU-bound, far below 1 = the process was waiting.",
        "",
        "| variant | " + " | ".join(strategies) + " | met | s/run | user/real |",
        "|---|" + "---|" * len(strategies) + "---|---|---|",
    ]
    for v in variants:
        row, met = [], 0
        real = user = 0.0
        nruns = 0
        for s in strategies:
            r = results[(v["name"], s)]
            flare_off = "--flare=0" in v["flags"]  # no separate flare-off target: part 2 only
            c, ok = cell(r["runs"], need, None if flare_off else early, early_need)
            row.append(c)
            met += ok
            real += r["times"].get("real", 0.0)
            user += r["times"].get("user", 0.0)
            nruns += len(r["runs"])
        spr = f"{real / nruns:.1f}" if nruns else "?"
        ur = f"{user / real:.2f}" if real else "?"
        lines.append(f"| {v['name']} | " + " | ".join(row)
                     + f" | {met}/{len(strategies)} | {spr} | {ur} |")
    lines += waves_table(variants, strategies, results)
    lines += hp_table(variants, strategies, results)
    lines += rooms_table(variants, strategies, results)
    lines += front_table(variants, strategies, results)
    lines += madness_table(variants, strategies, results)
    lines += events_table(variants, strategies, results)
    lines += ["", "Variants:", ""]
    for v in variants:
        extra = f" flags: `{' '.join(v['flags'])}`" if v["flags"] else ""
        if v.get("bot"):
            extra += f" bot: `{json.dumps(v['bot'], separators=(',', ':'))}`"
        lines.append(f"- **{v['name']}**: {v['description'] or '(no description)'}{extra}")
    return "\n".join(lines) + "\n"


def parse_args(argv):
    opts = {"seeds": 20, "strategies": None, "jobs": 3, "target": 0.5, "out": None,
            "work": None, "check": False, "list": False}
    names = []
    for a in argv:
        if a in ("-h", "--help"):
            print(__doc__)
            sys.exit(0)
        elif a == "--check":
            opts["check"] = True
        elif a == "--list":
            opts["list"] = True
        elif a.startswith("--") and "=" in a:
            k, v = a[2:].split("=", 1)
            if k not in opts or k in ("check", "list"):
                raise SystemExit(f"balance: unknown option {a} (see --help)")
            try:
                opts[k] = {"seeds": int, "jobs": int, "target": float}.get(k, str)(v)
            except ValueError:
                raise SystemExit(f"balance: bad value in {a}")
        elif a.startswith("-"):
            raise SystemExit(f"balance: unknown option {a} (see --help)")
        else:
            names.append(a)
    if opts["seeds"] < 1 or opts["jobs"] < 1 or not 0.0 <= opts["target"] <= 1.0:
        raise SystemExit("balance: need --seeds >= 1, --jobs >= 1, 0 <= --target <= 1")
    return names, opts


def main(argv):
    try:
        names, opts = parse_args(argv)
    except SystemExit as e:
        print(e, file=sys.stderr)
        return 2
    available = sorted(f[:-5] for f in os.listdir(VARIANTS) if f.endswith(".json"))
    if opts["list"]:
        for n in available:
            try:
                print(f"{n}: {load_variant(n)['description']}")
            except PatchError as e:
                print(f"{n}: BROKEN: {e}")
        return 0
    if not names or names == ["all"]:
        names = available
    known = bot_strategies()
    strategies = known
    if opts["strategies"]:
        strategies = [s for s in opts["strategies"].split(",") if s]
        bad = [s for s in strategies if s not in known]
        if bad or not strategies:
            print(f"balance: unknown strategies {bad} (known: {', '.join(known)})", file=sys.stderr)
            return 2

    work = opts["work"] or tempfile.mkdtemp(prefix="lt-balance-")
    if os.path.abspath(work).startswith(REPO + os.sep):
        print(f"balance: --work must be outside the repo ({REPO})", file=sys.stderr)
        return 2
    os.makedirs(work, exist_ok=True)
    # Validate and materialize every variant before starting any Godot run.
    variants, errors = [], []
    for n in names:
        try:
            v = load_variant(n)
            v["data"] = os.path.join(work, "data_" + n)
            if os.path.exists(v["data"]):
                shutil.rmtree(v["data"])
            materialize(v, v["data"])
            # No "bot" key: no flag, so the command line (and the RUN lines) stay as before.
            v["bot_flags"] = []
            if v["bot"]:
                bot_file = os.path.join(work, "bot_" + n + ".json")
                materialize_bot(v, bot_file)
                v["bot_flags"] = ["--bot-strategies=" + bot_file]
            variants.append(v)
        except PatchError as e:
            errors.append(str(e))
    if errors:
        print("balance: bad variant(s), nothing was run:", file=sys.stderr)
        for e in errors:
            print("  " + e, file=sys.stderr)
        return 2
    if opts["check"]:
        print(f"balance: {len(variants)} variant(s) OK, patched data under {work}")
        return 0

    godot = godot_bin()
    logdir = os.path.join(work, "logs")
    os.makedirs(logdir, exist_ok=True)
    commit = subprocess.run(["git", "-C", REPO, "rev-parse", "--short", "HEAD"],
                            capture_output=True, text=True).stdout.strip() or "?"
    dirty = subprocess.run(["git", "-C", REPO, "status", "--porcelain", "--", "sim", "tools",
                            "data"], capture_output=True, text=True).stdout.strip()
    meta = {"started": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
            "commit": commit + (" (dirty)" if dirty else ""), "jobs": opts["jobs"],
            "uptime_start": uptime(), "work": work}
    jobs = [{"variant": v["name"], "strategy": s, "data": v["data"],
             "flags": v["flags"] + v["bot_flags"]}
            for v in variants for s in strategies]
    print(f"balance: {len(jobs)} job(s) ({len(variants)} variant(s) x {len(strategies)} "
          f"strategies x {opts['seeds']} seeds), {opts['jobs']} at a time; work dir {work}",
          flush=True)
    t0 = time.time()
    results, failed = {}, []
    with concurrent.futures.ThreadPoolExecutor(max_workers=opts["jobs"]) as ex:
        futs = [ex.submit(run_job, godot, j, opts["seeds"], logdir) for j in jobs]
        for f in concurrent.futures.as_completed(futs):
            r = f.result()
            results[(r["variant"], r["strategy"])] = r
            state = f"FAILED: {r['problem']} (see {r['err']})" if r["problem"] else "ok"
            print(f"  {r['variant']}/{r['strategy']}: {state} "
                  f"real {r['times'].get('real', 0):.0f}s", flush=True)
            if r["problem"]:
                failed.append(r)
    meta["wall"] = time.time() - t0
    meta["uptime_end"] = uptime()
    md = report(variants, strategies, results, opts["seeds"], opts["target"], meta)
    out = opts["out"] or os.path.join(work, "report.md")
    with open(out, "w", encoding="utf-8") as f:
        f.write(md)
    print(md)
    print(f"balance: report written to {out}")
    if failed:
        print(f"balance: {len(failed)} job(s) failed; their cells are incomplete", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
