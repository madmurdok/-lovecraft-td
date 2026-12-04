# LT-183: Lab on an exported generated map, wave 2 flood check (LT-18 Q12)

Spec: LT-168 §6.1 row I14; LT-18 Q12 (waves 2, 3, 5, 6 Deep Ones move to the flood; wave 2 is
checked in the lab). Base: release-0.23.0 (flood sim LT-179, bot v2 LT-182).

## Setup

- Map: `tools/mapgen/export_map.gd --preset small --seed 1` (3 entries, one front), i.e. the
  shipped lab pair `tools/balance/maps/small_s1.map.json`. Waves: `small_s1.waves.json` with wave 2
  (index 1) edited into `tools/balance/maps/small_s1.flood_w2.waves.json`: its two entry Deep One
  groups (1 + 1, delays 8 and 24 s) are replaced by `"flood": {"volume": 20, "deep_ones": 2, "at_s": 8}`.
- Variants (`tools/balance/variants/lt183_*.json`): bot barricade policy on (`barricade_max 3`), as
  `lt182_v2_small`. Arms of the flood are patches of the flood block (and `barricades.json floor_cells`).
- Arms: `baseline` (v1 data), `lt182_v2_small` (same map, Deep Ones at the entries = what Q12 replaces),
  then the flood arms. 20 seeds x 4 strategies (mundane, occult, mixed, gate) per arm = 80 runs.
- Metrics (summed from the RUN lines): losses of 80; mean `waves_survived`; mean lighthouse HP left;
  **wave-2 HP lost** (`hp_lost_per_wave[1]`, the non-saturating metric: mean, and runs with any loss);
  HP lost in waves 1-3.
- Noise: 20 seeds; treat differences below about 0.3 of the wave-2 mean as noise.

## Results

Round 1 (rule: x2 and /2 next to baseline; base volume 20, deep_ones 2, same as today's 2 Deep Ones):

| arm | losses/80 | waves survived | HP left | wave-2 HP lost | runs with wave-2 loss | HP lost w1-3 |
|---|---|---|---|---|---|---|
| baseline (v1) | 80 | 5.55 | 0.00 | 2.77 | 54 | 6.59 |
| lt182_v2_small (entries) | 80 | 5.46 | 0.00 | 2.56 | 39 | 5.71 |
| flood V20 N2 | 80 | 5.60 | 0.00 | 0.00 | 0 | 3.61 |
| volume x2 (40) | 80 | 5.61 | 0.00 | 0.01 | 1 | 3.69 |
| volume /2 (10) | 80 | 5.62 | 0.00 | 0.00 | 0 | 3.67 |
| deep_ones x2 (4) | 80 | 5.59 | 0.00 | 0.56 | 24 | 4.14 |
| deep_ones /2 (1) | 80 | 5.60 | 0.00 | 0.00 | 0 | 3.90 |

Round 2 (bisect on deep_ones between 4 and a clearly strong value, floor, volume at N8):

| arm | losses/80 | waves survived | HP left | wave-2 HP lost | runs with wave-2 loss | HP lost w1-3 |
|---|---|---|---|---|---|---|
| deep_ones 8 | 80 | 5.39 | 0.00 | 2.85 | 38 | 6.03 |
| deep_ones 6 | 80 | 5.46 | 0.00 | 1.73 | 39 | 5.26 |
| deep_ones 4, floor_cells 3 (6 /2) | 80 | 5.59 | 0.00 | 0.56 | 24 | 4.14 |
| deep_ones 4, floor_cells 12 (6 x2) | 80 | 4.42 | 0.00 | 0.71 | 35 | 10.72 |
| deep_ones 8, volume 40 | 80 | 5.35 | 0.00 | 2.60 | 40 | 5.81 |

## Findings

- Every arm loses 80/80 and ends HP 0: on this untuned generated map all strategies die in waves
  6-8 whatever wave 2 does, so "losses" and "HP left" carry nothing here. Waves survived is flat
  (5.4-5.6). Wave-2 HP lost is the metric that separates the arms.
- **Volume does nothing for wave 2**: 10, 20 and 40 give 0.00 / 0.00 / 0.01 at N2, and at N8 volume 40
  gives 2.60 vs 2.85 (noise). Volume only decides where the Deep Ones can stand, not how many.
- **Count is the lever**: wave-2 HP lost 0.00 (N1), 0.00 (N2), 0.56 (N4), 1.73 (N6), 2.85 (N8).
- `floor_cells` 3: byte-identical to floor 6 at N4 (the spawn cells never reach the floor on this map,
  so the parameter is inert here). Floor 12 raised early damage (10.72 in waves 1-3) but it also moves
  the barricade floor of the bot, so it is not a clean flood reading.

## Verdict

**Too weak as written.** With today's 2 Deep Ones moved to the flood (V20, N2) wave 2 costs 0.00 HP
(0 of 80 runs hurt), against 2.56 HP (39/80) for the same map with entry Deep Ones and 2.77 (54/80) on
v1. The flood puts the Deep Ones deep inside the channel network, inside the towers' fire; they are
killed before reaching the lighthouse. Q12's "move" keeps the wave's danger only if the count is
raised: N8 gives 2.85 HP (38/80 runs), matching v2 entries (2.56) and baseline (2.77); N6 is still
below (1.73).

## Proposed numbers (owner picks)

- Wave 2: `"flood": {"volume": 20, "deep_ones": 8, "at_s": 8}` (volume 20 is as good as any 10-40;
  alternatively N6 for a softer wave 2, 1.73 HP). Risk: N8 replaces 2 Deep Ones with 8, so the
  Deep One drops (bone 749, amber 250 each) rise 4x; check the economy on wave 2-3.
- Leave `floor_cells` at 6 (inert at 3, confounded at 12).
- Waves 3, 5, 6 were not measured here (LT-183 is wave 2 only); do not scale them from this table.

## Reproduce / machine state

`python3 tools/balance/balance.py <variants> --seeds=20 --strategies=mundane,occult,mixed,gate --jobs=4`.
Summary script (scratchpad, not in repo) summed the RUN lines of each arm.
Machine was shared and loaded (load averages 5-280 during the runs); each arm one call, `/usr/bin/time -p`:

| arm | real s | user s | sys s | load at start |
|---|---|---|---|---|
| baseline | 538.58 | 1394.84 | 21.40 | 11.79 |
| lt182_v2_small | 579.03 | 1369.75 | 22.68 | 21.59 |
| flood V20 N2 | 638.60 | 1380.38 | 25.53 | 65.74 |
| volume x2 | 588.89 | 1358.01 | 23.79 | 79.55 |
| volume /2 | 532.59 | 1221.75 | 18.05 | 279.37 |
| deep_ones x2 | 388.19 | 1094.87 | 13.32 | 79.57 |
| deep_ones /2 | 195.64 | 630.22 | 6.83 | 31.13 |
| deep_ones 8 | 269.89 | 792.63 | 8.37 | 5.49 |
| deep_ones 6 | 223.73 | 703.93 | 8.54 | 9.85 |
| n4 floor 3 | 452.00 | 1149.69 | 15.71 | 7.51 |
| n4 floor 12 | 482.59 | 882.39 | 16.32 | 31.73 |
| n8 volume 40 | 353.40 | 1035.63 | 11.96 | 23.21 |

user is well above real (about 2-3 processes busy), so the runs were CPU-bound, not waiting.
Files added: `tools/balance/maps/small_s1.flood_w2.waves.json`, `tools/balance/variants/lt183_*.json`
(flood, vol_x2, vol_d2, n_x2, n_d2, n8, n6, n4_floor3, n4_floor12, n8_vol40).
