# LT-164: tilt/fov sweep in the real game (LT-149 §4.3 re-run)

Measure only. Branch tip 407b7d9 (release-0.17.0: jittered hex, polygon picking, terrace h 0.2,
height-aware b2 view). The owner's choice in LT-149 Q3 was "decide after F5": 30°/25° is
provisional. Nothing here records a decision.

## Method

- Window 1200x675 (`--resolution 1200x675`, root size 1200x676), camera at fit (zoom 1), b2 view,
  `-- --mute --view=b2 --sandbox --tilt=T --fov=F`, day, 10 (square) / 8 (hex) riflemen built.
- Metric as LT-149 §4.3: for each cell the vertical pick run along the screen column through its
  surface-lifted centre (`BoardView.cell_centre`), counted with the game's own
  `BoardView.cell_at_screen` (height-aware picking, terrace included), step 0.25 px, in base px.
  A cell whose centre does not pick itself counts as "hidden" (0 in every run).
- Rows: the 3 farthest map rows that contain the kind. Island = BUILDABLE, channel = PATH.
  The lab has no walkable "channel rows" in common, so the kinds are taken separately.
  Square (shipped harbour, 24x14): island rows 2-4 (50 cells), channel rows 1-3 (8 cells; one
  vertical path strip, so min = median). Hex (the LT-162 fixture `map.json`, 24x14 hex, rows of the
  shipped map; one straight path row): island rows 1-3 (44 cells), channel row 6 only (24 cells,
  the only path row, in the middle of the map, so it is not a far row).
- Probe: scratchpad `LT-164/sweep.gd`, driver `run.sh`. Machine: uptime start `load averages
  3.35 3.13 3.84`, end `4.24 3.41 3.84`; whole script `/usr/bin/time -p`: real 128.49, user 82.93,
  sys 24.00 (user+sys is 83 percent of real: the runs were CPU-bound, not waiting). Geometry only,
  so load does not affect the numbers. Hidden cells: 0 in every pair.

## Table: far-row minimum tap target, px (bold = at least 20)

| tilt | fov | square island | square channel | hex island | hex channel | all four >= 20 |
|---|---|---|---|---|---|---|
| 30° | 20° | **27.50** | **23.25** | **23.50** | **24.75** | yes |
| 30° | 25° | **26.50** | **21.75** | **23.00** | **24.50** | yes |
| 30° | 30° | **25.25** | **20.75** | **22.25** | **24.25** | yes |
| 35° | 20° | **25.25** | **20.50** | **22.00** | **22.50** | yes |
| 35° | 25° | **24.25** | 19.50 | **21.25** | **22.25** | no |
| 35° | 30° | **23.25** | 18.50 | **20.25** | **21.75** | no |
| 40° | 20° | **23.25** | 18.00 | **20.25** | **20.00** | no |
| 40° | 25° | **22.00** | 17.00 | 19.25 | 19.75 | no |
| 40° | 30° | **21.00** | 15.75 | 18.50 | 19.00 | no |

Square far-row height (row 1 to row 0 distance at the middle column, the LT-128 §15 metric):
30°/25° 25.49, 40°/25° 21.19, 40°/30° 20.01 (all now with the terrace lift in the projection).

## Screenshots (1200x675, fit, day)

| | fov 20° | fov 25° | fov 30° |
|---|---|---|---|
| square 30° | ![](LT-164/t30_f20_square.jpg) | ![](LT-164/t30_f25_square.jpg) | ![](LT-164/t30_f30_square.jpg) |
| square 35° | ![](LT-164/t35_f20_square.jpg) | ![](LT-164/t35_f25_square.jpg) | ![](LT-164/t35_f30_square.jpg) |
| square 40° | ![](LT-164/t40_f20_square.jpg) | ![](LT-164/t40_f25_square.jpg) | ![](LT-164/t40_f30_square.jpg) |
| hex 30° | ![](LT-164/t30_f20_hex.jpg) | ![](LT-164/t30_f25_hex.jpg) | ![](LT-164/t30_f30_hex.jpg) |
| hex 35° | ![](LT-164/t35_f20_hex.jpg) | ![](LT-164/t35_f25_hex.jpg) | ![](LT-164/t35_f30_hex.jpg) |
| hex 40° | ![](LT-164/t40_f20_hex.jpg) | ![](LT-164/t40_f25_hex.jpg) | ![](LT-164/t40_f30_hex.jpg) |

## Shimmer (3 s pan)

Pan captures at 30°/25° and 40°/25°, square and hex, zoom 2, 180 frames at max_fps 60 (2 px per
frame horizontally, direction flips at frame 90). Frames saved: `pan_<pair>_<map>_f30/f31`
(consecutive), `f90`, `f150`, in `docs/design/LT-164/`. Run real time 7.3 s for 180 frames
(CPU-bound, so the pan was slower than 60 fps; the per-frame step is what matters).

Notes: in all stills the jittered hex seams and the wall edges (dark lip on the island sides)
are clean: no stair-stepping, no broken or doubled seam lines, no wall edge flicker, at both
tilts. Walls are thinner at 30° (about 22 % shorter) and a little softer at the lip. A still
cannot show temporal crawl, and I did not video-diff the frames (no image library available), so
"no shimmer seen" rests on eight single frames and on one pair of consecutive frames compared by
eye. The owner should confirm by panning once in the real game.

## Against LT-149 §4.3 (prototype numbers)

- 30°/25°: prototype hex island 20.2, channel 20.5 at h 0.2 (flat 21.8/24.2). Real game: hex island
  23.0, channel 24.5; square island 26.5, channel 21.75. All above the bar, 2 to 6 px better.
- 40°/25° (shipped): prototype 16.2/15.8 at h 0.2. Real game: hex 19.25/19.75, square 22.0/17.0.
  Hex is 3 to 4 px better than predicted; square channel still fails (17.0).
- 35°/25°: prototype 18.5/18.0. Real game: hex 21.25/22.25 (pass), square channel 19.5 (fail).
- Why the numbers are higher: a different map (the fixture has fewer far rows with long vertical
  runs than the prototype's generated p1_small seed 3, 24x16), the channel kind taken from
  different rows (hex: the middle row), and the real terrace/polygon picking, where an island top
  gains its wall as pick area. Treat the table as the shipped-map answer, not a like-for-like
  proof of the prototype.
- The square channel is the binding case: it is one 1-cell-wide strip behind islands, so the
  island in front of it eats its depth. Nothing past fov 25° at 35° keeps it at 20.
- fov 20° buys about 1 px over 25° at every tilt; fov 30° loses about 1 px.

## Options for the owner

1. **Keep 30°/25° (Recommended).** Benefit: every cell kind on both maps passes (min 21.75 square
   channel, 23.0 hex island); room of 1.75 px over the bar; no work. Risk: more top-down, walls
   about 22 % shorter than at 40°, so the relief reads weaker; the board is taller at fit
   (413 px against 357 px on the square harbour).
2. **35°/20° as a compromise.** Benefit: a bit more angle for the relief; square channel 20.50 and
   hex 22.0/22.5 still pass. Risk: only 0.5 px of margin on the square channel, so any
   larger map or narrower window fails; fov 20° is flatter, closer to orthographic.
3. **Keep the shipped 40°/25° and rely on zoom for the far row.** Benefit: the strongest
   angled look, board 357 px tall. Risk: the square channel is 17.0 px and hex islands 19.25 at
   fit, below the LT-128 20 px bar; 32x18 maps need zoom anyway.

Recommendation: option 1, and confirm shimmer and wall readability by panning at 30° in the
real game (F5) before the owner decides.

## Owner decision (2026-11-30)

"35°/20°". The b2 camera ships at tilt 35°, fov 20° (was 40°/25°); every far-row cell stays at least 20 px on both maps (square channel 20.5 px is the tightest).
