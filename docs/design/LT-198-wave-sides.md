# LT-198: wave sides, rift blocks, enemy fronts, shipped two-front map (design, S1)

Task T14 of LT-168 §6.2. Data only in the game; the code for every field already exists
(§3). Owner decisions this note builds on (LT-197, 2026-12-06): starting gold "600 + поздняя
морская волна"; side table "Сдвинуть на 3-ю" = waves 1..10 `L L S L S S L S S S`; target:
two-front wave reached about 6, like the all-sea control at 300 gold (6.14). The owner picks
every shipped number; the lab (S-next) confirms.

**Two conflicts found** (§2): wave 2 now carries a flood (LT-184) but the side table makes
it land, and the side table makes wave 9 sea while LT-168 §2.3 split it to land. Both need
an owner answer before the data slice (§7, Q2 and Q3).

## 1. Which map ships

`data/map.json` today is `small_s1` (LT-184): one front, 24x16 hex, three sea entries
`entry_1..3`, 197 buildable cells. A wave `side` on a one-front map is a load error
(`sim/config.gd:_check_sides`, "the map has one front; remove \"side\""), so the side table
cannot ship on `small_s1` at all. The map has to change.

Recommended: ship `tools/balance/maps/two_front_s1.map.json` as `data/map.json`, re-exported
by `tools/mapgen/export_map.gd --preset two_front --seed 1` (default params, `sink_pct` 60),
byte-identical to the lab file. Every LT-197 number (3.25 / 4.0 / 4.74 / 6.68) was measured
on exactly this map; another seed would be unmeasured.

| | small_s1 (today) | two_front_s1 (proposed) |
|---|---|---|
| size | 24 x 16 | 57 x 18 |
| entries | 3 sea (east) | 2 land (west, column 0, rows 3 and 11) + 2 sea (east, rows 1 and 14) |
| lighthouse | row 8, column 2 (west edge) | centre, row 6, column 28, on a rock spine |
| buildable `.` | 197 | 456 |
| water `~` / rock `^` / path `#` | 22 / 103 / 58 | 182 / 200 / 183 |
| route ids | `entry_1..3` | `land_1, land_2, sea_1, sea_2` |

For the player: the lighthouse moves to the middle of a map twice as wide; each night the
enemies come from one side only (the HUD/camera show which, LT-194 `scenes/board/front_view.gd`),
west waves bring rifts (holes that open near the path and release extra creatures unless lit),
east waves bring the sea and its floods. The player now has to split towers between two
defences. `small_s1` stays as a lab file (`tools/balance/maps/small_s1*`); LT-184's flood
lab variants keep working.

Consequence for LT-184's decision Q2 ("Раскидать по 3 входам"): the `entry_1..3` route keys
disappear. On a two-front map the exporter drops every group `route`
(`export_map.gd:set_sides`), and the sim spreads a wave's groups over its side's routes in
turn (`sim/core/systems/route_system.gd:group_routes`, lines 57-75: group j walks
`side_routes[j % k]`). So the spread the owner chose survives, over 2 routes per side.

## 2. Conflicts between the side table and the current data

### 2.1 Wave 2: flood on a land wave

LT-184 put a flood in waves 2 (V20 N6 at 8 s), 3 (V20 N5) and 5 (V20 N12). The owner's side
table makes wave 2 land. A flood wave is sea by definition, in three places:

- loader: `sim/config.gd:_check_sides` (lines 320-326, X4): "a flood needs side \"sea\"";
- design: LT-168 §2.2, "`flood` is allowed only on `side: \"sea\"`";
- sim: `sim/rules/flood_rules.gd` (line 57) puts flood cells only east of the spine.
- the exporter's auto side (`export_map.gd:auto_sides`, fixed in LT-184 B2) calls a flood
  wave sea; with an explicit `--sides` csv it does not drop the flood, so exporting the
  owner's table from today's `data/waves.json` gives a file the loader rejects.

Waves 3 and 5 are sea in the table: their floods stay. Only wave 2 must change. Options (Q2):

- **A. Drop wave 2's flood (recommended).** Wave 2 = 12 cultists from the west plus the
  default rift: `rift_hybrids(12, 4)` = 3 hybrids. Closest to what the lab measured as
  "late sea" (12 cultists + 2 Deep Ones + 4 rift hybrids, 1,790 HP; A = 1,440 HP). Gentler
  start, which suits a target that is expected to fall short (~5.4 vs ~6).
- **B. Keep the flood's weight as rift creatures.** 6 Deep Ones x 135 = 810 HP ≈ 3 hybrids
  (720), so the rift releases 6 hybrids instead of 3 (2,160 HP). Wave 2 as heavy as the owner
  tuned it on `small_s1`, but heavier than anything measured on two-front.
- **C. Make wave 2 sea (keep the flood).** Table back to `L S S ...`: the first sea wave at 2,
  which measured 3.25 against 4.0 for the late table. Reverses the owner's LT-197 choice.

### 2.2 Wave 9: the side table says sea, LT-168's split says land

LT-168 §2.3: waves 9 and 10 list both a shoggoth (land only, Q4) and Deep Ones (sea only),
so neither side loads as written; the proposed cut was wave 9 land, wave 10 sea. The owner's
table `L L S L S S L S S S` came from the lab variant `lt197_late_sea`, which inherited the
mechanical "sea if it has Deep Ones" side for wave 9 and did not enforce fronts (LT-197
sweeps §3 caveat). So the table's wave 9 = S was never a separate choice. It also cannot be
measured: in `lt197_late_sea` no run reached wave 8 (distribution 3: 106, 4: 42, 5: 27,
6: 1, 7: 24); at 600 gold a few might. This is a design call, not a lab one. Options (Q3):

- **A. Wave 9 land, its 6 Deep Ones become 3 extra rift hybrids (recommended).** Table
  `L L S L S S L S L S`: land waves 1, 2, 4, 7, 9. The west defence stays in use to the end;
  wave 9 keeps its shoggoth. Risk: differs from the literal table at wave 9.
- **B. Wave 9 land, Deep Ones simply removed** (rift by the formula only, 19 hybrids). Same
  side table as A, wave 9 lighter by 810 base HP (about 6%).
- **C. Wave 9 sea as in the table**, its shoggoth becomes 15 hybrids (3,600 / 240 = 15, equal
  HP). Land waves end at 7: the last three nights all come from the sea and the west towers
  stand idle.

## 3. What is code and what is data

All of it is implemented; T14 only writes data.

| field | file | parsed / checked by | used by |
|---|---|---|---|
| `"two_front": true` | `data/map.json` | `sim/defs/map_def.gd` (line 81; route ids `land_N`/`sea_N`, lines 190-198; `side_route_ids`, `route_side`, `side_of` lines 331-355) | routes, rifts, floods, view |
| wave `"side"` | `data/waves.json` | `sim/defs/waves_config.gd:parse` (lines 76-78); `sim/config.gd:_check_sides` (lines 304-338: X2 missing side on a two-front map, X3 side on a one-front map, X4 flood needs sea, X5 group enemy lacks the front) | `route_system.gd:group_routes` (round robin per side) |
| wave `"rift"` | `data/waves.json` | `waves_config.gd:parse` (lines 71-75); `sim/config.gd:_check_rifts` (lines 341-369: R1 rift needs land, R2 spawn type has land front, R3 not flying) | `sim/core/systems/rift_system.gd` (`plan`, `on_wave_start`, `step`), `sim/rules/rift_rules.gd` |
| wave `"flood"` | `data/waves.json` | `waves_config.gd:parse` (lines 66-70); `_check_flood`, `_check_sides` X4/X6 | `sim/core/systems/flood_system.gd` |
| enemy `"fronts"` | `data/enemies.json` | `sim/defs/enemy_def.gd:parse` (lines 75-76), `_parse_fronts` (line 93); default both (`MapDef.FRONTS`, line 24); `has_front` (line 37) | the X5/X6/R2 checks above |
| starting gold | `data/economy.json` `starting_gold` (300 today) | `sim/defs/economy_config.gd` | the economy; one shipped map, so no per-map gold is needed |

The wave multipliers (`hp_mult`, `speed_mult`) apply to every creature that enters,
including rift and flood ones (`spawn_system.gd:_enter`, `_wave_mults`), so "equal HP"
inside one wave holds after the multiplier.

`data/enemies.json` has no `fronts` today. To add: `deep_one` `["sea"]`, `shoggoth`
`["land"]`; cultist, hybrid and night-gaunt keep the default (both), so no key.

## 4. Waves 9 and 10: the numbers

Base HP from `data/enemies.json`: cultist 60, hybrid 240 (armour 2), Deep One 135,
night-gaunt 165, shoggoth 3,600 (armour 5, leak 5, horror drain 2.5). Rift size by the
exporter's rule `rift_hybrids(n, 4)` = max(1, (n + 2) div 4), n = the wave's group creatures.

**Wave 9 (land, Q3 A).** Groups: shoggoth 1, cultist 46, hybrid 18, Deep One 6, gaunt 10.

- Deep Ones: 6 x 135 = 810 HP. As hybrids: 810 / 240 = 3.375 -> 3 (720 HP, -11%) or 4
  (960, +19%); 3 is nearer. (As cultists: 810 / 60 = 13.5 -> 14 cultists, 840 HP, but the
  rift would then release two kinds.)
- Rift by the formula without the Deep One group: n = 1 + 46 + 18 + 10 = 75,
  (75 + 2) div 4 = 19 hybrids. Plus 3 = **22 rift hybrids** (5,280 HP).
- Wave 9 base HP: 3,600 + 2,760 + 4,320 + 1,650 = 12,330 in groups + 5,280 rift = 17,610
  (with the Deep Ones and a 19-hybrid rift it would be 12,330 + 810 + 4,560 = 17,700: equal
  to within 0.5%). A lit rift halves its creatures at the freeze (`rift_rules.gd:halve`), so
  the player can cut the converted Deep Ones; Deep Ones could not be cut that way.

**Wave 10 (sea).** Groups: shoggoth 2 (interval 30 s), cultist 46, hybrid 18, Deep One 6,
gaunt 16.

- Shoggoths: 2 x 3,600 = 7,200 HP; 7,200 / 240 = **30 hybrids**, exactly equal HP.
- Not equal in other respects (Q4): armour 2 instead of 5 (each hit does more), speed 0.9
  instead of 0.5 (they arrive sooner), no horror drain, and **leak damage 30 x 1 = 30 instead
  of 2 x 5 = 10**: the lighthouse has 20 HP, so if a third of the new hybrids leak the run
  ends where two leaked shoggoths would not. The lab cannot see this (runs do not reach
  wave 10); it is a design call.
- Timing: the shoggoth group spawns at 0 s and 30 s. Proposed replacement group:
  `{"type": "hybrid", "count": 30, "interval": 2}` at delay 0 (0-58 s), a separate group in
  the shoggoths' slot (group index 0 -> route `sea_1`; the round-robin note in §6).

## 5. Expected test fallout

LT-184 changed the map and 47 of 180 suites failed. This change is wider: map (57x18,
two-front, new route ids), waves (sides, rifts on five land waves, wave 2/9/10 content),
fronts, gold 600. Estimate **40-70 failing suites**, by cause:

1. **Test-owned one-front maps inherit the shipped `side`.** Suites that replace the map
   (about 40 write their own `map.json`; 11 via `SimTestBase.make_config`, 17 via
   `own_map`) keep the shipped waves, which will carry `side` on every wave: X3 "the map
   has one front; remove side" for each. One root cause, one helper fix (§6, step T1); the
   rifts on those copies would also start releasing hybrids on test maps (R3 allows rifts on
   one-front maps), so strip `rift` there too.
2. **Suites on the real data** (89 load `res://data` or `real_config()`; 54 open the game
   scene) now get the two-front map: geometry (lighthouse in the centre, 4 entries), route
   ids (`entry_N` literals in 10 suites: route_plan_v2, board_v2_route_game, bot_two_front,
   export_map, route_field_provider, two_front_waves, barricade_test_base, config_valid,
   bot_exposure, map_def), rifts in waves 1, 2, 4, 7, 9 (extra creatures where a test counts
   enemies), and the bigger board in UI and lighting tests.
3. **Shipped-number pins**: `starting_gold` 300 in config_valid (lines 34, 340) and
   tower_placement (line 26); shipped wave content (wave 2 flood, waves 9/10 groups) in
   config_valid, flood_config, flood_sim, rift_config, two_front_waves, config_reject.
4. **Offset-cell loops** (`for y in height: for x in width`), the LT-184 follow-up: now 31
   suites (`grep -rlE "for y in (range\()?[a-z_.]*\.height" tests`). On hex the offset loop
   walks a skewed set; on a 57-wide map with water and a rock spine more of them may miss
   the cells they need.
5. Not affected: `golden_replay` (frozen `tests/fixtures/golden_data/`), lab files under
   `tools/balance/maps/` (unchanged).

**It needs its own migration slices**, as in LT-184: (a) the data slice lands the data and
the helper fix of cause 1, then runs every suite alone once in one background script
(LT-184 S4 method, ~40 min) to get the measured failing list; (b) a design pass sorts it by
cause; (c) 2-3 test groups with no file in common. Cause 1's fix belongs in the data slice,
since without it the failing list is mostly noise.

## 6. Edit map

Order matters: edit `data/waves.json` by hand first, then export, then patch.

| step | file | change |
|---|---|---|
| D1 | `data/waves.json` wave 2 (`flood` block, lines 30-34) | Q2 A: delete the `flood` block. (Q2 B: also delete it; the rift count is patched in D5.) |
| D2 | `data/waves.json` wave 9 (`hp_mult` 1.92 at line 234) | Q3 A/B: delete the `deep_one` group (its `type` at line 220). Q3 C: replace the shoggoth group with `{"type": "hybrid", "count": 15, "interval": 2}` instead. |
| D3 | `data/waves.json` wave 10 (`hp_mult` 2.16 at line 273) | replace the shoggoth group (its `type` at line 239; count 2, interval 30) by the Q4 choice, e.g. `{"type": "hybrid", "count": 30, "interval": 2}` |
| D4 | export | `Godot --headless --path . -s res://tools/mapgen/export_map.gd -- --preset two_front --seed 1 --out <scratch> --sides land,land,sea,land,sea,sea,land,sea,land,sea` (Q3 C: `...,sea,sea,sea`). Reads `res://data/waves.json` by default. Check `cmp <scratch>/two_front_s1.map.json tools/balance/maps/two_front_s1.map.json` = identical, then copy both files to `data/map.json` and `data/waves.json`. The exporter drops every group `route`, writes `side` on every wave and the default rift block (count 3, near 12, spread 4, at_s 10, open_s 8; `rift_hybrids(n, 4)` hybrids) on every land wave. Keep `build_phase_seconds`. |
| D5 | `data/waves.json` | hand patches after the export: wave 9 rift `spawns` count 19 -> 22 (Q3 A); wave 2 rift count 3 -> 6 (Q2 B only). Check the exported rift counts are 3 / 3 / 6 / 14 / 19 for waves 1, 2, 4, 7, 9 before patching. |
| D6 | `data/enemies.json` | `"fronts": ["sea"]` on `deep_one`, `"fronts": ["land"]` on `shoggoth` |
| D7 | `data/economy.json` line 2 | `starting_gold` 300 -> 600 (after the lab confirms, §6.1) |
| T1 | `tests/config_test_base.gd:_strip_shipped_routes` (lines 72-81) and `tests/sim_test_base.gd:_apply_edits` (lines 41-56) | cause 1 of §5: when a test writes its own one-front map, its copy of the waves loses `side` and `rift`. The strip cannot run before `fn` unconditionally (tests that keep the real two-front map, e.g. an `enemies.json` edit, need the sides; tests of X3 write a side on purpose). Proposed: strip in `_apply_edits` when `rows` is not empty, and give `own_map` callers a dir-level helper `own_map_in(dir, rows, extra)` that writes the map and strips the two keys; X3 tests write `side` after it. |
| T2 | tests | pin updates of §5 cause 3 (gold 600, new wave content); the rest after the measured list. |
| G | `GDD.md` / `docs/` | wherever the shipped map, starting gold 300 or the wave list is described (none found by `grep` for "300" + gold in `docs/*.md` today; check `GDD.md`). |

Round-robin note for D3: `group_routes` gives group j the side route `j % k` with k = 2 on
each side, counting every group of the wave. After D2/D3 the wave 10 groups are
hybrid30 (0 -> `sea_1`), cultist (1 -> `sea_2`), hybrid18 (2 -> `sea_1`), Deep One
(3 -> `sea_2`), gaunt (4 -> `sea_1`). If the owner wants the 30 new hybrids on a different
route from the 18, put them after the hybrid group or swap cultist and hybrid order; not
worth a question, the lab cannot see wave 10.

### 6.1 Must confirm (lab slice, before D7 is final)

The combination 600 gold + late sea table was never measured together; floods were never
run on the two-front map (the LT-197 two-front waves had none). Expected wave reached ~5.4
(4.74 at 600 gold + about 0.7 for the late table, if they add).

- **M1 shipped candidate**: a variant pointing at the edited `data/` (map, waves with floods
  in 3 and 5, rifts, fronts, 600 gold). 20 seeds x 10 strategies, report wave reached
  mean/median, the wave distribution, losses, HP left, towers built, lit-rift share. Target
  ~6 (all-sea control 6.14 at 300 gold, LT-197).
- **Control that tells the arms apart**: the same data at 300 gold must come out about 1.5
  waves lower (LT-197: +1.5 per 300 gold). If it does not move, gold measured nothing here.
- **If M1 is short** (below about 5.5): double, do not nudge: run 1200 gold (6.68 measured
  without floods/late table), then bisect 900 between 600 and 1200, 1-2 more steps. **If M1
  overshoots** (above about 6.7): run 300 and bisect at 450.
- **Floods on two-front**: count flood Deep Ones spawned in waves 3 and 5 (must be > 0: the
  flood only uses cells east of the spine, `flood_rules.gd` line 57) and the share of runs
  that die in wave 3 and 5 against `lt197_late_sea`'s 106/200 in wave 3.
- **Wave 2 without its flood**: share of deaths in wave 2 (expected near 0, as in
  `lt197_late_sea`).
- **Waves 9/10**: report how many runs reach them. If none, say "the 9/10 split was not
  measured" rather than drawing a conclusion.
- Record `uptime` and `/usr/bin/time -p` with the runs (LT-197: ~800 s real per 200-run
  variant at `--jobs=4`).
- One look at the game window (`-- --mute`) on the shipped data: the map loads, the side
  marker and camera pan follow the wave's side, rifts and the flood show. The shipped game has
  never loaded a two-front map from `data/` before.

## 7. Owner questions (plain words, for the form)

Context for all four: the game moves to a new map where the lighthouse stands in the middle;
each night the enemies come from one side only, west (land, with rifts: holes in the ground
that open near the road and release extra creatures unless a tower lights them) or east
(sea, with floods: water rises and Deep Ones climb out). Some enemies can only come from one
side: Deep Ones only from the sea, the shoggoth only by land.

**Q1. Which map the game ships.** The side-by-side waves you chose need a map with two
sides; the current map (small, all three entrances from the sea) cannot hold them.
- *Ship the two-front map the lab measured (Recommended).* 57x18 cells, lighthouse in the
  centre, 2 land and 2 sea entrances, about twice the building room. Benefit: every lab
  number behind your gold and side choices was measured on exactly this map. Risk: the game
  has never shipped it; a whole new layout for players, and 40-70 automated tests need
  rewriting (a separate task slice).
- *Keep the current small map for now, postpone sides.* Benefit: nothing breaks this
  release. Risk: the two-front work (rifts, sides, fronts) stays invisible to players, and
  LT-198 does not meet its goal.

**Q2. Wave 2 has a flood, but your side table makes wave 2 a land wave.** A flood is a sea
event; a land wave cannot have one (the game refuses to load it).
- *Remove the flood from wave 2 (Recommended).* Wave 2 becomes 12 cultists from the west
  plus a rift releasing 3 hybrids. Benefit: an easy second night, close to what the lab
  measured for your table; helps reach the target ~6 waves, which is expected to fall a
  little short. Risk: the flood tuning you picked for wave 2 (6 Deep Ones) is dropped.
- *Remove the flood but keep its strength in the rift (6 hybrids instead of 3).* Benefit:
  wave 2 stays as hard as you tuned it. Risk: harder than anything measured on this map;
  may push the result further below ~6.
- *Make wave 2 a sea wave again.* Benefit: keeps your flood. Risk: undoes your "first sea
  wave at 3" choice; the lab measured 3.25 waves reached for that table against 4.0.

**Q3. Wave 9: land or sea?** Wave 9 has both a shoggoth (land only) and 6 Deep Ones (sea
only), so it must lose one of them. Your table says sea, but that came from an automatic
rule, not a separate choice; the earlier design proposed land. The lab cannot help: almost
no test game reaches wave 9.
- *Land; the 6 Deep Ones become 3 more creatures from the rifts (Recommended).* Table
  L L S L S S L S **L** S. Benefit: the west defence still matters near the end; the wave
  keeps its shoggoth and its full strength (to within 0.5%). Risk: differs from your table at
  wave 9.
- *Land; the Deep Ones are simply removed.* Benefit: simplest. Risk: wave 9 about 6% lighter.
- *Sea, as in your table; the shoggoth becomes 15 hybrids of the same total health.*
  Benefit: exactly your table. Risk: the last land wave is wave 7; for the final three
  nights the west towers have nothing to do.

**Q4. Wave 10 is a sea wave; its 2 shoggoths become hybrids.** Equal total health is 30
hybrids (2 x 3,600 = 30 x 240). They are not equal in other ways: hybrids are faster, less
armoured, and each that reaches the lighthouse takes 1 of its 20 HP, so 30 hybrids can do
30 damage where 2 shoggoths do 10.
- *30 hybrids, one every 2 seconds (Recommended).* Benefit: what the task asked for (equal
  health); a final "tide" instead of two giants. Risk: if the defence breaks they hit far
  harder than the shoggoths; untestable in the lab (games do not reach wave 10).
- *15 hybrids (half the health, closer in lighthouse damage: 15 vs 10).* Benefit: wave 10
  does not become a sudden wall. Risk: the final wave is 3,600 base health lighter than
  before; the ending may feel easier.
- *20 hybrids (two thirds).* Benefit: a middle point. Risk: a nudge the lab cannot check
  either.

## 8. Owner decisions (2026-12-07)

- Q1 map: "Карта с двумя фронтами (Recommended)" - ship two_front_s1 (seed 1) in `data/map.json`.
- Q2 wave 2: "Убрать затопление (Recommended)" - delete wave 2's flood; the exported default rift stays (3 hybrids).
- Q3 wave 9: "Суша, +3 из разломов (Recommended)" - side table L L S L S S L S L S; Deep One group removed, wave 9 rift 19 -> 22.
- Q4 wave 10: "30 гибридов (Recommended)" - shoggoth group becomes `{"type": "hybrid", "count": 30, "interval": 2}`.
- Starting gold 600 stays provisional until the lab (§6.1) confirms it; the owner picks the shipped number.
