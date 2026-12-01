# LT-185: land-entry count skew on the two-front preset (design note, S4)

Status: decided. Option C shipped (091a36c). B' was prototyped in LT-185/S7 and missed the gate
(west k=4 on 5 attempt-0 maps, gate 10; 14 below east), so it was dropped. Owner accepted the
remaining west k skew: "Оставить C, перекос принять (Recommended)".

Probes: `two_front()`, `attempt()` (not `generate()`, which
hits the attempt cap until LT-186), seeds 1..120, attempts 0..2 (360 attempts) unless stated.
Baseline = branch head abbe115.

## 1. Diagnosis

Baseline: S2 12/240 (seeds 1..80) and 14/360. Complete attempt-0 layouts: west k 1/2/3/4 =
47/35/16/3, east 31/26/26/18.

**Too few land-entry candidates.** The mesh is the same on both sides, but the west has fewer
places that can hold an entry:

| after step 6b, 120 meshes | west (text column 0) | east (next to the sea) |
|---|---|---|
| cells that may hold an entry | 13 per map (11-15 mainland rows, one cell each) | 21 per map (18 rows, ragged sea band + coast) |
| share of those cells that are CHANNEL | 23 % (366/1562); columns 1-4: 40-46 % | 22 % |
| valid candidates per map (CHANNEL, or an inlet passing `_inlet_ok`) | 5.6 | 8.1 |
| meshes where all k bands have a candidate, k=3 / k=4 | 85 / 42 of 120 | 106 / 87 |

- Column 0 is the grid edge, so its cells have fewer neighbours. `_mesh` turns a cell into
  CHANNEL when it touches a lower region, and with fewer neighbours that happens about half
  as often as on columns 1-4.
- Inlets do not make up for it: 56 % of west inlet candidates fail `_inlet_ok` (thin 796,
  split 544, island <= island_min 212; ok 1240).
- **R4 redraws k.** Each terminal try draws k again, so a large k that cannot fit is replaced
  until a small one does. Per try (head): west k=4 fails S2 in 201 of 289 tries (70 %), k=3
  in 119/293, k=2 in 26/271. East k=4 fails in 63/205.
- **Second cause, both sides:** the required network (S5/S6/S1) fails about 35 % of tries at
  every k. R4 redraws k after those failures too, so the east is also a little skewed toward
  small k. That part is not a land-entry problem.

## 2. Options (each prototyped in a throwaway worktree, then removed)

All options are two-front only. small/large x hex/square digests (seeds 1..20, attempts 0..2,
240 lines) are byte-identical to f8e3203 for every option. Determinism: 10/10 repeated attempts
identical. Spine and meet-only-at-L: 0 violations.

| option | S2 /240 | S2 /360 | a0 west k1..4 | a0 east k1..4 | notes |
|---|---|---|---|---|---|
| head | 12 | 14 | 47/35/16/3 | 31/26/26/18 | |
| A: entries on text columns 0-1 | 5 | 6 | 41/33/24/5 | 39/30/19/15 | breaks spec §1.2 "column 0" (252 maps) |
| B: carve a road from column 0 to the nearest mesh cell when a band is empty | 11 | 13 | 44/36/18/3 | 30/27/26/18 | 439 carves: 292 cut off an island piece under island_min, 60 not thin, 79 ok |
| C: bands over the candidate rows, not over all mainland rows | 4 | 8 | 44/38/22/3 | 29/35/24/19 | no terrain change |
| D (diagnostic): k drawn once per attempt, kept across R4 | 73 | 113 | 20/25/11/3 | 13/11/18/17 | shows how many meshes can actually hold k |
| C+D | 51 | 78 | 20/25/15/4 | 14/16/14/20 | |

- **A**: benefit: the least code (one comparison), and S2 drops by half. Risk: it is a spec
  change (an entry 1 cell in from the edge), the column-0 runs that 6b keeps no longer match
  the entry column, and the k skew barely changes.
- **B**: benefit: no new draws, and every band can in principle be filled. Risk: as prototyped,
  a carve rejects itself when it leaves an island piece under island_min, so it almost never
  helps. Variant **B'** (not prototyped): turn such pieces into ROCK, as C7 does. That costs
  buildable cells near the land edge and needs `_inlet_ok`'s thinness check.
- **C**: benefit: the best S2 result, no terrain change, and the spine, meet-only-at-L, per-side
  5c and sinking are untouched (only the band limits move). Risk: entries can sit closer
  together than a row band (the "not next to a placed entry" rule still holds). §1.2 needs one
  sentence changed. It does not fix k=4, because the mesh has too few candidates (D: k=4
  completes on 3-4 of 120 meshes).
- **D** answers why: with k fixed, S2 jumps to 113/360. Many meshes cannot hold 3-4 land
  entries at all. Band rules (A, C) cannot fix that; only more candidates can (B', or a mesh
  that reaches column 0 as often as columns 1-4).

## 3. Recommendation and target

1. Ship **C** now: S2 12 -> 4/240, small change, no terrain change.
2. Add more candidates with **B'** (carve, with cut pieces under island_min turned into ROCK).
   The code slice prototypes it first, with this gate:
   - S2 at most 6/240 (seeds 1..80, attempts 0..2);
   - attempt-0 west k at most 12 below east in every bucket (east's own skew comes from the
     shared S5/S6 retries);
   - west k=4 on at least 10 complete attempt-0 maps.
3. If B' misses the gate, **owner decision**: keep C alone and accept the skew, or cap the land
   side at `entries_max` 3. The edge-mesh option (make column 0 as dense as columns 1-4 in
   `_mesh`) was not prototyped and is the next candidate.

## 4. Edit map (sim/mapgen/map_generator.gd, line numbers at abbe115)

Change:
- `_terminals_two` (doc 257-266, body 267-341): C: before the band loop, collect the west
  candidate rows (a helper with the same filter as the band loop: CHANNEL, or ISLAND next to
  the mesh passing `_inlet_ok`; not next to SEA). Band `b` of `k` covers candidate rows
  `[b*n/k, (b+1)*n/k)`; with n < k use the old bands (S2 as today). B': when `ec` is empty on
  the west, call the carve helper (no draw).
- New helper `_carve_inlet` (B'): BFS from the band's column-0 ISLAND cells that are not next
  to SEA or ENTRY (ascending index) over west ISLAND cells to the first cell next to CHANNEL;
  the path becomes CHANNEL; pieces under island_min touching the path become ROCK; undo if the
  thinness check fails.

Read (do not change): `attempt` (89-150, R4 loop at 128), `_restore` (408-425), `_inlet_ok`
(1006-1068, thinness check), `_mesh` (514-525), `_prune_spurs` (821-886, column-0 runs kept),
`_land_components` (1840).

Update docs/design/LT-168-two-front-map.md §1.2 ("one per row band of the mainland") to match C.
Tests (LT-187): pin a seed where a mainland band has no candidate but the candidate-row bands
fill k, and the digests of the one-front presets.
