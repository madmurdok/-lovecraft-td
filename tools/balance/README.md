# Balance lab

Bots play the game on patched copies of `data/` and report, per balance variant and bot
strategy, how many runs they won and lost. Use it to try a balance idea without editing
`data/`: write a variant, run it next to `baseline`, compare the rows.

The goal set by the owner (LT-56): bots lose at least 10 of 20 runs. The table marks each
strategy that meets the target.

## Run

```sh
python3 tools/balance/balance.py baseline oil_price_1          # these variants, 20 seeds
python3 tools/balance/balance.py all --seeds=5                  # every variant, 5 seeds
python3 tools/balance/balance.py baseline --strategies=mundane,occult --jobs=4
python3 tools/balance/balance.py --list                         # variants and descriptions
python3 tools/balance/balance.py all --check                    # validate patches, run nothing
```

Options:

| option | default | meaning |
|---|---|---|
| `--seeds=N` | 20 | runs per strategy (seeds 1000 .. 1000+N-1, as in `tools/bot_runs.gd`) |
| `--strategies=a,b` | all | strategies to play; the list is read from `tools/bot/strategies.json` (row order) |
| `--jobs=N` | 3 | Godot processes at a time (one process = one variant x one strategy) |
| `--target=F` | 0.5 | a strategy meets the target when it loses at least `ceil(F * seeds)` runs |
| `--out=FILE` | `<work>/report.md` | where to write the markdown table (it is also printed) |
| `--work=DIR` | new temp dir | patched data dirs and logs; must be outside the repo |
| `--check` | | validate and write the patched data, run nothing |

Requires only `python3` and Godot (`$GODOT`, else `godot` on `PATH`, else
`/Applications/Godot.app`). In a fresh checkout or worktree run `godot --headless --import --path .`
once first: without `.godot/` the bot fails to parse (`Could not find type "GameConfig"`) and every
job reports 0 RUN lines. A Godot process still running after 120 + 60 x seeds seconds is killed
and its job fails (`timeout after N s`). Exit code 0 ok, 1 a Godot run failed (its `.err` log is named),
2 a bad variant, patch or option (nothing is run).

20 seeds x 6 strategies is about 8-15 minutes of CPU per variant (LT-30 S13: 499-996 s real per
5-strategy arm, three at a time). Start small (`--seeds=2`) to check a variant runs at all.

## Add a variant

Create `tools/balance/variants/<name>.json`:

```json
{
  "description": "one line: what changes and why",
  "patch": {
    "economy.json": { "lighthouse": { "oil": { "price": 1 } } },
    "towers.json": { "towers": { "rifleman": { "levels": { "0": { "damage": 30 } } } } },
    "waves.json": { "waves": { "*": { "groups": { "0": { "count": 10 } } } } }
  },
  "flags": ["--flare=0"]
}
```

All keys are optional (`baseline.json` has only a description).

- `patch` maps a file in `data/` to an object that is deep-merged into it. An object merges
  key by key; any other value (number, string, bool, a whole array) replaces the old value.
- Array items are addressed by an object whose keys are:
  - an index: `"0"`, `"2"`, `"-1"` (last item);
  - `"*"`: every item;
  - `"field=value"`: every item whose `field` equals `value` (e.g. `"type=deep_one"`).
- A patch only changes values that exist. A key or index that is not in `data/`, a missing
  data file, or a value of another type (a string where a number was) is an error that names
  the variant, the file and the path, and nothing is run.
- Exception: optional config keys that `data/` leaves out may be added (`OPTIONAL_KEYS` in
  `balance.py`): per-wave `hp_mult` / `speed_mult` in `waves.json` (LT-111), e.g.
  `"waves.json": {"waves": {"4": {"hp_mult": 2}}}`. `"4"` is the 0-based index (wave 5);
  `dam_levels` in `barricades.json` (LT-245, see *Barricades* below).
- `flags` are passed to `tools/bot_runs.gd` (see its header): `--flare=0`, `--lighthouse=0`,
  `--upgrades=0`, `--branch=rifleman:b`. `--seeds`, `--data`, `--out`, `--strategies` and
  `--bot-strategies` belong to the runner and are refused.
- Crew off (LT-32): `"crew.json": {"enabled": false}` (why `enabled` exists despite crew.json
  being optional). The bot's crew policy is two optional tunables patched through `bot`:
  `{"tunables": {"crew_reserve": 2}}` (men held by day, default 0 = plays as crew off) and
  `post_min_live` (live enemies that trigger the night posts, default 4).
- Barricades (LT-182): the bot's barricade policy is off unless a `bot` patch sets
  `{"tunables": {"barricade_max": 3}}` (live barricades kept, default 0) and data has
  barricades; `barricade_min_cover` (default 2) is the acting towers that must cover a cell.
- Dam height (LT-245, LT-210 §8 A6): in a sea-level flood a standing barricade counts
  `dam_levels` sea levels higher (default 1, `BarricadeConfig.dam_levels`); `0` = barricades
  raise no dam (the water passes a barricade cell without taking it). Set it with
  `"patch": {"barricades.json": {"dam_levels": 0}}`, and turn the bot's barricade policy on in
  both arms, or the arms are identical by construction: `lt245_dam_on` / `lt245_dam_off`
  (shipped spit map, 20 waves, `barricade_max` 3, dam 1 / 0). On `spit_01` the dam can only
  change the wave 15 flood (level 2), and only for a barricade on one of 9 height-1 channel
  cells; the level-1 floods (waves 8, 13) are the same with or without a dam. The bot places
  barricades by route fire, not by flood, so with 1 seed and `mundane`/`occult` (LT-245 dry
  run) both arms played identically (7 / 11 barricades built).
  LT-247 adds a flood-aware policy, off by default: `{"tunables": {"barricade_flood": 1}}`
  (dams kept at once, default 0) makes the bot, on the day before a sea-level flood, build a
  barricade on the forecast cell that keeps the most cells dry (at least `barricade_flood_min`,
  default 2, its own cell included), swapping out its weakest route-fire barricade (least
  covering towers) when at `barricade_max`; it removes its dams the first day the next wave
  has no sea-level flood. With `dam_levels` 0 no cell keeps more than itself dry, so the bot
  plays as the route-fire bot. RUN lines carry `dams_built` (dams built this run) and
  `flood_cells` (flooded cells summed over the run's floods); balance.py prints no table for
  them, read them from the logs. Variants `lt247_dam_on` / `lt247_dam_off`: `barricade_max` 3,
  `barricade_flood` 1, dam 1 / 0 (each arm plays its own rules; LT-247 note §5).
- Two-front look-ahead (LT-204): on a two-front map a day build scores each cell against the
  next `front_lookahead` waves (default 3, weights 4/2/1 by distance, so the next wave counts
  most); one-front maps ignore it. A variant returns to the next-wave-only bot with
  `{"tunables": {"front_lookahead": 1}}` (0 is a parse error).
- The patched data still goes through the game's config validation; a value it rejects fails
  that variant's runs with `config errors: ...` in the `.err` log.

### Map variants (`files`, LT-182)

The optional key `files` maps a file in `data/` to a JSON file under `tools/balance/maps/`
that replaces the whole data file in the variant's copy, **before** `patch` is applied (so a
patch edits the replaced file). Use it for a different map and the waves that go with it:

```json
{
  "description": "a generated one-front v2 map, barricade policy on",
  "files": { "map.json": "small_s1.map.json", "waves.json": "small_s1.waves.json" },
  "bot": { "tunables": { "barricade_max": 3 } }
}
```

- A key that is not a file in `data/`, a path that is absolute or leaves `tools/balance/maps/`
  (`..`), a missing file, or a file that is not valid JSON is an error naming the variant;
  nothing is run.
- On a v2 map a wave group without `route` walks `route_ids[0]`; ship a `waves.json` that
  sets `route` per group to use every entry. A copied `waves.json` does not follow later
  edits of `data/waves.json`.
- Make a map pair with the exporter: `Godot --headless --path . -s
  res://tools/mapgen/export_map.gd -- --preset small --seed 1 --out tools/balance/maps --waves tests/fixtures/lab_waves_lt198.json` writes
  `small_s1.map.json` (the generated v2 map) and `small_s1.waves.json` (`tests/fixtures/lab_waves_lt198.json`, the volume-flood waves the lab files were made from,
  with each wave's groups cycling `entry_1..n`). The default `data/waves.json` has `level` floods that only a v3 map (the spit preset) can load, so the exporter exits 2 on any other preset without `--waves`. Shipped: `lt182_v2_small` (small, seed 1, 3 entries).
- The bot needs no flag: it plays the variant's data directory.
- LT-216: `rooms.json` is the one key allowed although `data/` lacks it. Since LT-256 the game
  ships `data/rooms.json` (rooms on, LT-225 x0.35 prices, start $300, no day timer), so
  `baseline` plays rooms on, and a `rooms.json` patch without `files` edits the shipped copy.
  `maps/rooms_v1.rooms.json` / `rooms_v1.crew.json` are copies of
  `tests/fixtures/rooms_full.json` / `crew_rooms.json` (the pre-LT-225 prices) and do not
  follow later edits. Variants `rooms_v1`, `rooms_cost_x2`, `rooms_cost_d2` (integer floor),
  `rooms_shrine_free` (Shrine $0, no prerequisite, `bot.tunables.shrine_night` 1). Variants
  older than LT-256 without `files` now run rooms on; their recorded results stay as history.
  The pre-LT-225 rooms variants above (`rooms_v1`, `rooms_cost_x2`, `rooms_cost_d2`,
  `rooms_shrine_free`) patch no `build_phase_seconds`, so since LT-256 they run with no day
  timer (LT-216 measured them with 40 s): a re-run is not comparable to LT-216-measure.
- LT-256: a `files` value `null` drops that data file from the variant's copy (a patch of it is
  then an error). `pre_rooms` is the 0.32 game: `"rooms.json": null`, `crew.json` ->
  `maps/pre_rooms.crew.json` (the crew file without the Initiates row), start $1000, day
  timer 40: the rooms-off reference. `lt225_ref300` is the same with start $300. (`enabled:
  false` alone is not enough: the loader still validates a disabled rooms.json, and its
  Ritual chamber names the Initiates crew kind.)

### Two-front variants (LT-196)

`--preset two_front` writes a waves file the two-front map loads: no group `route` (the sim
round-robins over the side's routes), a `side` per wave and a `rift` block on every land wave.

- `--sides auto|land|sea|<csv>`: `auto` (default) = `sea` for a wave with a `deep_one` group
  or a `flood` block, else `land` (5 land / 5 sea on today's data); `land`/`sea` = every wave;
  a csv names one per wave.
- Enemy fronts (LT-198): a group whose enemy's `fronts` lacks its wave's side (a shoggoth at
  sea, a Deep One on land) is written as hybrids of about the same HP (`round(count * hp /
  hybrid hp)`, at least 1), one printed line per swap, so the file loads.
- `--rift <json>` overrides keys of the block `{"count": 3, "near": 12, "spread": 4, "at_s": 10,
  "open_s": 8}` (LT-168 §3.1). Spawns scale per wave: `round(n / d)` hybrids (halves up, at
  least 1), n = the wave's group creatures, d = `--rift-per` (default 4). A `--rift` with
  `spawns` writes that list verbatim on every land wave (`--rift-per` with it: exit 2).
- `--params <json>`: generator parameter overrides (`MapGenParams.from_dict`), e.g.
  `{"sink_pct": 100}`; `--name <stem>`: output stem (default `<preset>_s<N>`).
- `--sides`, `--rift`, `--rift-per` on a one-front preset, an unknown key or a csv of the wrong
  length: exit 2. One-front output drops each wave's `side` and `rift` (LT-198).

Shipped (map seed 1, the first seed that exports and loads): `lt196_two_front` (`--sides auto`)
and `lt196_two_front_allsea` (`--sides sea --name two_front_s1_allsea`, same map: the all-sea
control, no rifts). On a two-front map the RUN lines add `centre_kills`/`tower_kills` (the last
tower that hit an enemy gets its kill; centre = within R = `MapGenParams.two_front().tower_range`
of the lighthouse) and `rift_sites`/`rift_lit`/`rift_spawned`/`rift_base`; the report adds a
**Two fronts** table right after the HP table (centre-kill share, lit-rift share, both pooled;
rift spawned/base; wave reached, mean/median), per strategy and `all`.

Sweeps on top of `lt196_two_front`'s `files` (LT-197):

| Sweep | x2 / /2 |
|---|---|
| rift `near` | `"patch": {"waves.json": {"waves": {"side=land": {"rift": {"near": 24}}}}}` / `6` |
| rift `count` | same path, `"count": 6` / `1` |
| `sink_pct` | a map exported with `--params '{"sink_pct": 100}' --name two_front_s1_sink100` / `30` |
| side table | `lt196_two_front` vs `lt196_two_front_allsea` |
| rift strength | waves re-exported with `--rift-per 2` / `8` |

### Vary the bot's strategies (`bot`, LT-112)

The optional key `bot` patches a copy of `tools/bot/strategies.json` (see *Add a strategy*
below) with the same rules as `patch`, so an A/B of a build order or a tunable needs no edit in
the repo:

```json
{
  "description": "mundane builds a harpooner every second tower; upgrades from tower 3",
  "bot": {
    "tunables": { "build_first": 3 },
    "strategies": {
      "name=mundane": { "cycle": ["rifleman", "harpooner"] },
      "name=occult": { "cap_floor": 20, "branches": { "rifleman": "b" } }
    }
  }
}
```

- Rows are addressed like any array: `"name=<strategy>"` (an unknown name is an error), an
  index or `"*"`.
- Arrays replace arrays: `cycle` / `prefix` are given whole, never merged item by item (an
  object patch on an array still addresses items, e.g. `"cycle": {"0": "harpooner"}`).
- Objects merge: `branches` keeps the towers it does not name. A row may also get the
  optional fields it leaves out (`prefix`, `branches`, `cap_floor`, `on_blocked`, `fallback`,
  `fallback_max`, `buy_sanity`, `about`), and `branches` any tower id (`BOT_OPTIONAL_KEYS`).
- `--check` rejects an unknown row or key, a value of another type and a renamed strategy (the
  lab plays the repo file's names). Rules across fields (`cap_floor` needs `on_blocked`) and
  tower ids are checked by the bot's loader at run time: a bad table fails that variant's runs
  with `strategies.json errors: ...` in the `.err` log.
- The runner writes the copy to `<work>/bot_<variant>.json` and passes it to the bot as
  `--bot-strategies=<path>` (reserved, like `--data=`). A variant without `bot` gets no such
  flag, so its command line and RUN lines are the same as before LT-112.

Shipped examples reproduce LT-30 S13 arms: `baseline` (A), `beam_off` (B), `flare_off` (D),
`oil_price_1` (F), `lighthouse_half_cost` (H).

## Read the table

- Rooms table (LT-216, only when RUN lines carry `rooms`): a row per room built, `k/N dM` =
  runs that built it of N, median day M; then means per run: `rooms built`, `room gold`,
  `locked waits`, `slot beams` (LT-290: beam levels bought because no place was free),
  `gold left`, `wave reached`, and one row per `unlocks_used` key
  (`tower:<id>`, `branch:<t>.<b>`). RUN keys: `rooms`, `room_gold`, `arrivals`, `unlocks_used`,
  `locked_waits`, `slot_beams`, `rooms_unreachable`.

```
| variant | mundane | occult | ... | met | s/run | user/real |
| baseline | 10/10 **yes** | 13/7 no | ... | 3/6 | 7.9 | 0.95 |
```

- A cell is `wins/losses` out of `--seeds`, then **yes** when the strategy meets the target
  (loses at least `ceil(target * seeds)`), else `no`. `(k t/o)` counts runs that hit the bot's
  cap of 6 simulated minutes per wave (30 for 5 waves; neither won nor lost).
- LT-68 two-part target: with the flare on, a strategy meets the target when it loses at least
  `ceil(target * seeds)` runs AND survives waves 1..3 (the first half of the waves) in at least
  `ceil(0.75 * seeds)` runs (15 of 20); the cell then carries `eN`, the runs that survived them.
  Flare-off variants (`--flare=0`) are judged on the losses part only; runs without
  `waves_survived` too.
- `met`: strategies meeting the target out of those played.
- `s/run`: mean real seconds per bot run in this row. `user/real`: CPU seconds per wall second;
  near 1 the runs were CPU-bound, far below 1 they were waiting (load, disk).
- The header records the commit (`(dirty)` when `sim/`, `tools/` or `data/` has uncommitted
  changes), seeds, target, and `uptime` at start and end: compare timings only between reports
  taken under similar load.
- A second table, "Where runs end" (LT-68), shows per strategy the losses in wave 1..N joined
  by `.` (e.g. `0.0.3.12.5`: 3 runs lost in wave 3, 12 in wave 4, 5 in wave 5), then the mean
  waves survived in brackets. `all losses by wave` sums the row; `early ok` is the share of all
  runs in the row that survived the first half of the waves (waves 1..3 of 5).
- A third table, "Lighthouse HP left" (LT-116), shows per variant and strategy the `mean/median`
  of `lighthouse_hp` at run end (e.g. `7.4/8.0`; 0 for a lost run). It separates variants that
  both win every run (how close the wins were); a lost run is always 0, so variants that both lose
  every run show `0.0/0.0` here and are told apart by "Where runs end" (wave reached).
  Runs whose RUN line lacks `lighthouse_hp` (old logs) are left out of the statistic, not counted
  as 0; `-` when none carry it, and the table is omitted when no run does.
- A last table, "Sim events per run" (LT-139), shows per variant and event type the mean count
  per run of every sim event (`SimEvent.Type` names, sorted) that occurs in the variant's runs.
  The bot counts every event type generically (RUN `events`, plus `event_deltas`:
  `"<TYPE>:<reason>"` -> summed `delta`, and `event_flags`: `"<TYPE>.<field>"` -> events with
  that bool field true), so a new event type appears here with no lab edit.
- Per-run detail (all RUN fields: flares, lighthouse level, gold, sanity, ...) is in
  `<work>/logs/<variant>.<strategy>.log`, one `RUN {json}` line per run.

Wins vary with seeds (loot is random): 2 seeds tell whether a variant runs, not whether it is
balanced. Compare variants at 20 seeds.

## Add a strategy

The bot's strategies are rows of `tools/bot/strategies.json` (LT-101), played in row order.
To add one, append a row; no code changes, and the lab picks it up (`--strategies=<name>` or
all):

```json
{"name": "probe", "about": "rifleman, harpooner repeated",
 "cycle": ["rifleman", "harpooner"], "branches": {"rifleman": "a", "harpooner": "a"}}
```

Fields: `prefix` (built once, first), `cycle` (then repeated), `branches` (tower -> L3 branch
`a`/`b`; a tower not listed stays at L2), `cap_floor` with `on_blocked` (`"skip"`, or
`"fallback"` with `fallback` and `fallback_max`), `buy_sanity`. The shared `tunables`
(`build_first`, `flare_min_live`) sit at the top of the file. The schema and the validation
rules are in `docs/design/LT-101-bot-strategies-data.md` §3; a bad file stops the bot before
any run (exit 1). Adding a row adds a strategy to the golden replay too
(`tests/golden_runs.gd`), so regenerate the golden digests (`tools/golden/regen.gd`).

## Tests

```sh
python3 -m unittest discover -s tools/balance/tests -v   # balance.py (stdlib; some tests run Godot headless)
scripts/test.sh tests/bot_upgrade_test.gd                 # the bot's --strategies= flag (gdUnit)
scripts/test.sh tests/strategy_table_test.gd              # tools/bot/strategies.json loader, interpreter, run cap (gdUnit)
```

The Python suite does not import the Godot project itself. In a fresh checkout or worktree
(no `.godot/` cache) run `Godot --headless --path . --import` once first, or the tests that
run Godot scripts (`test_promote_map.py`, `CheckMapCliTest`) fail with parse errors (LT-241).
