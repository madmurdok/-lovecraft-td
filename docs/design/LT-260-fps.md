# LT-260: full-board FPS, diagnosis (slice S1)

Status: partial. Run r1 (15 towers, sanity 100) is complete. Run r2 (2 towers) finished but was disturbed:
the load reached 105 during it. Runs r3 (5 towers, sanity 0) and r4 (a repeat of r1) were stopped on the
owner's request: the probe was bringing the game window forward every 5 s. The focus A/B below ran
instead, and its result means every further measurement needs an owner decision (section 6).

## 1. Cause in one line
Every tower now adds about 9 draw calls and about 0.6-1 ms of main-thread work. Most of that comes from
the plinth (the stone base under each tower card): it is drawn as 4-5 separate filled polygons plus an
outline, and Godot does not batch these, so each polygon is its own draw call. The card, glow and aim
textures add 3-4 more draw calls per tower. On top of that, every board size pays a fixed cost of 8-10 ms
to redraw the ground SubViewport every frame (the 3D board, b2). LT-62 drew a tower as a batched letter
plate, so neither cost existed then.

## 2. Method
- Scratch copy of the worktree (`$scratch/lt260/proj`, APFS clone). The worktree's production files are
  unchanged. The copy adds `Engine.has_meta("lt_*")` toggles in `entity_layer.gd` and `lighting.gd`, and
  timers around `EntityLayer._draw` (figures), `draw_ground`, `aims.update` and `figure_light.prepare`.
- Probe `probe260.gd`: seed 4242, `--sandbox`. It builds the 4 rooms, then towers in the LT-150 S2 order
  up to N, calls wave 1, waits 12 s (night 1.0, 3 enemies on the board), pauses the game clock (the board
  still redraws every frame), turns vsync off, then runs the arms in sequence. Each arm waits 1 s, then
  samples for 4 s. Medians are taken per arm.
- Window: boot-fit 2356x1326, focused, `--mute`. The probe quits itself.
- Columns:
  - `ms`: wall time per frame.
  - `script`: post_draw(prev) -> pre_draw. Physics, process and every `_draw` callback.
  - `r+swap`: pre_draw -> post_draw. Render submission plus waiting on the GPU.
  - `rcpu`: viewport render CPU time. GPU timers return 0 in the Compatibility renderer.
  - `draws`: `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`.
  - `fig`: ms spent in `EntityLayer._draw`.
- Draw-call counts are exact and repeat in every arm. The ms values move with machine load. In r1 the base
  arm drifted from 54 ms to 31 ms as the load fell, so ms values are compared only with the neighbouring
  base arm, and the quieter second half of the run is preferred.
- Machine: Iris Plus, 8 cores. A multipass VM (qemu, gitlab-1, `-smp 2`) holds about one core and was left
  running.

## 3. Results, r1: 15 towers (12 rifleman + necronomicon_reader + resonator + elder_sign), sanity 100
Load before 19.67, after 6.93. `/usr/bin/time -p`: real 205.7, user 105.0, sys 31.7.

| arm | ms | script | r+swap | rcpu | draws | fig | vs neighbouring base |
|---|---|---|---|---|---|---|---|
| base (first) | 54.3 / 50.0 | 45 / 42 | 8.2 / 7.7 | 6.2 / 5.9 | 184 | 17.5 / 16.4 | |
| no tower figures | 36.3 | 31.5 | 4.9 | 1.8 | 53 | 6.3 | -131 draws, -4.3 rcpu, -11 fig |
| no card body | 37.8 | 31.5 | 6.2 | 3.0 | 169 | 12.2 | -15 draws |
| no glow layers | 32.9 | 27.1 | 5.8 | 2.6 | 169 | 10.6 | -15 draws |
| no aim layer | 30.0 | 24.6 | 5.5 | 2.4 | 172 | 8.5 | -12 draws |
| **no plinth** | 27.0 | 22.9 | 4.0 | **1.34** | **110** | 9.0 | **-74 draws** (5 per tower); lowest rcpu of the block |
| no notches + state dot | 41.3 | 33.9 | 7.8 | 3.9 | 167 | 15.6 | -17 draws |
| base | 47.0 | 38.8 | 8.7 | 6.9 | 184 | 17.6 | |
| no post halos / no aim update / no CPU tint | 51.1 / 48.5 / 49.1 | | | 7.0 | 184 | 19.1 / 16.7 / 17.2 | none: the aim update is ~0.9 ms, the tint ~0.2 ms |
| no enemies (3) | 38.3 | 32.0 | 6.4 | 5.0 | 178 | 12.1 | -6 draws |
| base | 34.9 | 30.0 | 6.4 | 5.1 | 184 | 11.2 | |
| no tower glow layer / 2D lights off / fog off | 31.8 / 28.7 / 28.4 | | | 4.5-4.7 | 183 / 184 / 183 | ~9.8 | 1-4 ms each (GPU fill); fog -3.1k prims |
| annexes off / lighthouse 3D off | 30.8 / 31.7 | | | 4.3 | 183 / 181 | | within noise |
| base | 33.1 | 27.0 | 6.0 | 4.7 | 184 | 10.4 | |
| **ground SubViewport frozen** | **22.7** | 15.2 | 7.2 | 3.2 | 171 | 9.9 | **-10 ms**; prims 42.6k -> 19.2k (fixed cost, not per tower) |
| EntityLayer hidden | 19.1 | 15.4 | 3.5 | 0.9 | 47 | 0 | -14 ms |
| base | 31.0 | 25.5 | 5.5 | 4.3 | 184 | 9.5 | |
| skip the 12 riflemen | 23.2 | 19.7 | 5.4 | 1.4 | 79 | 5.0 | -8 ms, -105 draws (8.75 per rifleman), -0.38 ms fig per rifleman |
| skip harpooner / necro / resonator / elder sign | 32.8 / 34.4 / 36.7 / 36.7 | | | | 184 / 176 / 174 / 176 | | 8-10 draws each (harpooner: none on this board) |
| base / live (clock running) / base | 37.2 / 40.8 / 33.8 | | | | 184 / 183 / 180 | | live costs ~+5 ms (shots, fx, moving aims) |
| no figures + no tower glow + lights off | 17.7 | 14.0 | 3.6 | 1.4 | 48 | 3.6 | -15 ms vs base 32.5 |
| half window (1178x663) | 25.6 | 18.1 | 6.4 | 4.8 | 180 | 10.6 | -7 ms: about 20% of the frame depends on resolution |
| half window + no tower figures | 16.7 (60 fps) | 12.2 | 4.6 | 1.4 | 49 | 4.0 | |

r2, 2 towers (rifleman + necronomicon_reader). Load before 6.93, after 105 (disturbed). real 213.3,
user 78.0, sys 21.4. Draws were 64 in every arm. In the quietest stretch the base arm ran at 23.3 ms with
rcpu 1.6 and fig 3.3. Freezing the ground there gave 15.6 ms (prims 41.9k -> 18.7k). So the ground cost
is the same on the 2-tower board.

Reading:
- Growth from 2 to 15 towers in the paused night scene: about 23 ms -> 31-33 ms, draws 64 -> 184. That is
  about 0.6-0.8 ms and 9 draw calls per tower, plus ~5 ms more while the clock runs.
- Plinth: 74 of the 131 tower draw calls. It is also the largest render-CPU item (rcpu 6.9 -> 1.3).
- Textures (card, glow, aim, aim glow): 12-15 draw calls each across the board. Notches and the state dot
  add 17.
- GDScript in `_draw_figures` takes 10-17 ms at 15 towers, about 0.4-0.7 ms per tower. Halos, the aim
  update and the CPU tint are negligible, so the cost is in drawing geometry: plinth polygons, projections
  and transforms.
- Fixed, independent of tower count: the ground SubViewport is redrawn every frame (~8-10 ms, 42k
  primitives), 2D lights and fog take 2-4 ms each, and resolution-dependent fill takes ~7 ms.
- The old LT-150 S2 numbers (19 fps) came from a live run at load 22-77. Paused and quieter, the 15-tower
  board runs at ~30 fps with vsync off.

Not bisected: the releases before 3D board b2 need the LT-62 probe API (old fields), so bisecting is not
cheap. The per-part toggles above already locate the cost.

## 4. Fix options (expected gains at 15 towers, sanity 100)
| option | what changes | expected gain | risk | visible change |
|---|---|---|---|---|
| A. One batched mesh for all plinths | Draw all plinths as one vertex-coloured mesh: one `draw_mesh` or `draw_polygon` with every triangle, rebuilt only when the camera or the tower set changes. It stays in the figure layer, drawn before the figures. | -70 draws, rcpu -4..5 ms, fig -4..6 ms: **~8-11 ms, about 30 -> 40 fps** | Medium. Today a plinth is depth-sorted with the figures: an enemy in front covers a plinth behind it. Drawn first, all plinths sit under every figure. Selection and preview tints have to go into the vertex colours. | An enemy standing behind a tower draws over that tower's base front edge (0.14 cell tall). Barely noticeable. |
| B. Texture atlas per tower kind | Pack the card, glow, aim and aim-glow textures (and a white pixel for notches and dots) into one atlas texture per kind (or one for all kinds). One tower's commands then batch into 1-2 draw calls. | -40..55 draws, rcpu -2..3 ms: **~3-4 ms** | Low. `BuildingArt._load` builds `AtlasTexture`s. Mipmap bleed between regions needs padding. | None. |
| C. Ground SubViewport only when needed | Split the static ground (map, terrace texture) from the animated layers (fog, fx, wards, route) so the static part renders once (`UPDATE_ONCE` on change). Or redraw the ground at half rate or half resolution. | up to **-8..10 ms**, on every board, 2 towers included | Medium-high. The ground layers share one SubViewport. Lights and fog animate every frame, and the half-rate variant makes the fog step visibly. | None with a clean split. Ground animation at half rate with the cheap variant. |

A + B together bring the 15-tower board close to the 2-tower draw count (~65-80). Adding C also lowers
the floor that every board pays. Smaller extra (D): cache per tower, per camera, the result of
`figure_scale`, `building_top`, `aim_transform`'s fixed part and `card_rect`. `figure_scale` and `depth`
call `surface_h` -> `cell_at_ground`, which runs point-in-polygon tests on up to 7 hexes each call. Worth
~2-4 ms.

## 5. Edit map
Change:
- `scenes/board/entity_layer.gd:439` `draw_plinth`; `:940` `_draw_building` (plinth call, notches, aim
  order); `:527` `_draw_figures` (draw a plinth batch before the sorted figures; option A); `:395`
  `_plinth_entry` (the cache to extend with triangles and colours).
- `scenes/board/entity_layer.gd:851` `_draw_card`, `:911` `_draw_aim`, `:927` `_draw_state_dot`,
  `:1001` `_draw_post_card` (atlas regions; option B).
- `scenes/board/building_art.gd:235` `_load`, and `_texture` (atlas build, option B).
- `scenes/board/board_3d.gd:84` `_ready` (`render_target_update_mode` at `:90`, option C);
  `scenes/board.gd:391` `_draw` (queues every ground layer each frame; option C).
- `scenes/board/board_view.gd:275` `figure_scale`, `:269` `depth`, `:220` `surface_h`, `:163`
  `cell_at_ground` (caching, option D).

Read:
- `scenes/board/entity_layer.gd:234` `draw_ground`, `:887` `aim_transform`.
- `scenes/board/board_projection.gd:48` `to_screen`: it rebuilds `camera_transform().affine_inverse()` on
  every call.
- `scenes/lighting.gd:199` `_apply_night`, `:350` `_sync_tower_lights`.
- `scenes/board.gd:131/135` (`GroundEntityLayer` and `EntityLayer` setup).

Search note: g-mesh does not index GDScript, so these come from grep on known symbols.

## 6. Focus A/B (owner request: measure without stealing focus)
15-tower board, same seed. Window `--resolution 1280x720 --position 0,40` in both arms. The probe was
paused, vsync off, 12 base arms of 5 s each.
- F: launched directly, one `window_move_to_foreground` at the start only.
- V: `open -g` (launched behind the other windows), never brought forward.

Per arm the probe logs the focus share and the change in `Engine.get_frames_drawn` against process frames.
For V, `/usr/bin/time` measures `open`, so its user and sys are ~0.

| run | load before / after | real (s) | focus share | frames drawn / process frames | draws | ms median per arm |
|---|---|---|---|---|---|---|
| F1 | 19.28 / 18.66 | 90.0 | 0.00 (focus lost at once) | 326/583 in the first arm, then **0** | 186 (stale) | 11.8-27 |
| V1 | 18.66 / 19.01 | 87.3 | 0.00 | **0 / 3186** | 0 | 12.6-22 |
| F2 | 19.01 / 55.63 | 95.6 | 0.35 in arm 1, then 0 | **1356 / 1356** (every frame drawn) | 182 | 29-57 |
| V2 | 24.25 / 46.16 | 96.8 | 0.00 | **1 / 3800** | 186 (stale) | 9.9-20 |

Verdict: **V does not match F.** A window launched behind other windows draws nothing: `frames_drawn`
stays put, and its 50-100 "fps" are the process loop running without rendering (the LT-62 symptom). Focus
itself is not what matters. In F2 the window lost focus after a few seconds but stayed uncovered, and every
frame was rendered at a plausible 29-57 ms. Visibility is what matters, and the probe cannot ensure it
without bringing the window forward. A measurement counts only if `frames_drawn` advances on every
frame; the probe now logs this.
The remaining arms (r3: sanity 0 on 5 towers; r4: a quiet repeat of r1) are not run. See question 2.

## 7. Questions for the owner (plain words)
1. **The stone base under each tower.** It is the biggest single cost: each base is drawn as 5 separate
   pieces, and with 15 towers that is 74 of the 184 drawing commands per frame. Merging all bases into one
   piece gains about 10 fps on a full board (about 30 -> 40). The catch: a monster walking behind a tower
   would be drawn over that tower's base front edge (a thin strip, 1/7 of a cell tall) instead of
   disappearing behind it. Options:
   - (a) accept that small layering change and get the big gain;
   - (b) keep exact layering and merge only the tower textures (option B, about 3-4 fps, invisible);
   - (c) do both, plus the ground redraw (option C), for the largest gain at more work.
2. **How to measure FPS without disturbing you.** macOS does not draw a game window that sits behind other
   windows, so a hidden measurement shows fake high numbers. Focus is not required: an uncovered window in
   a corner rendered correctly while you typed elsewhere. Options:
   - (a) run measurements while you are away, with the window brought forward as before;
   - (b) a small 1280x720 window in a screen corner that you keep uncovered, never brought forward. The
     probe throws out any run where frames stop being drawn.
   - (c) a second display or desktop kept for the game window.
3. **Target.** LT-62 had ~40 fps on a full board. Is ~40 fps (option A + B) enough, or do you want the
   2-tower level (~45-55 fps, needs option C as well)?

## 8. Owner decisions (2026-12-22)
- Q1/Q3: "A + B: основания и атлас (Recommended)": one batched plinth mesh (A) plus a texture atlas per
  tower kind (B); target ~40 fps on the 15-tower board. C and D are out of scope for this task.
- Q2: "Окно в углу, я его не закрываю (Recommended)": every later measurement uses a 1280x720 window in a
  screen corner, never brought forward; a run where `frames_drawn` stops advancing is discarded. Before and
  after are measured in the same window, so they are compared with each other, not with LT-62/LT-150.

## 9. Before/after measurement (S13)

### Method
- before = release-0.36.0 at 58d9509 (throwaway worktree, imported once); after = perf/LT-260-full-board-fps at c755607.
- Probe: the S1 probe (`probe260.gd`, scratch copy) with 25 base arms of 5 s. The game is paused after a 12 s wave, so the board
  keeps redrawing with 3 enemies in view; vsync off. The first arm is a warm-up and is dropped; the other 24 arms (120 s) give the
  frame-time percentiles. `fps p10` is 1000 / p90 of frame ms, `p1` is 1000 / p99.
- Window: `--resolution 1280x720 --position 0,40 -- --mute`, started with `open -g`, never brought forward. Seed 4242, `--sandbox`.
- Boards: 15 towers at `--sanity=100` (12 rifleman + necronomicon_reader + resonator + elder_sign) and 5 towers at `--sanity=0`.
  The actual sanity is 72 on the 15-tower board (occult towers cap it, as in S12); 0 on the 5-tower board.
- Gate: an arm counts only if `Engine.get_frames_drawn()` advances with the process frames (ratio >= 0.97, no 5 s arm below 0.5).
  Arms where the window got covered (frames_drawn stops partway through) are discarded and rerun once; rerun rows have `_redo` / `_x` / `_y`.
- Load gate: 1-min load < 25 (it was 1.8-4.5 throughout). CPU is the process CPU time (`ps`) at the end; `/usr/bin/time` wraps `open`
  and reads user/sys ~0, so only `real` is meaningful there.

### Table (all runs; DISCARD = frames_drawn stalled, partial arms shown for information only)
| arm | commit | board | fps med | p10 | p1 | frame ms med | draws avg | drawn/process | sanity | load before / after | real (s) | process CPU | verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| b15_1 | 58d9509 | 15 t, s100 | 60.8 | 58.3 | 54.0 | 16.44 | 182.0 | 1.000 | 72 | 2.05 / 3.32 | 143.8 | 1:40 | ok |
| a15_1 | c755607 | 15 t, s100 | (143.8) | - | - | - | 58.0 | 0.219 | 72 | 3.32 / 3.05 | 143.4 | 1:51 | DISCARD (6 of 24 arms drawn, 108.8 fps) |
| b5_1 | 58d9509 | 5 t, s0 | (145.1) | - | - | - | 103.0 | 0.000 | 0 | 3.05 / 2.12 | 143.5 | 1:30 | DISCARD (nothing drawn) |
| a5_1 | c755607 | 5 t, s0 | (129.1) | - | - | - | 66.7 | 0.629 | 0 | 2.12 / 2.24 | 143.6 | 1:40 | DISCARD (16 of 24 arms, 120.5 fps) |
| b15_2 | 58d9509 | 15 t, s100 | 78.4 | 69.4 | 63.9 | 12.75 | 182.0 | 1.000 | 72 | 2.24 / 2.40 | 143.4 | 2:03 | ok |
| a15_2 | c755607 | 15 t, s100 | - | - | - | - | - | - | 72 | 2.40 / 2.35 | 132.9 | - | DISCARD (process ended at arm 22, no final line; its 21 arms were all drawn, 108.3 fps) |
| a15_1_redo | c755607 | 15 t, s100 | 101.5 | 66.4 | 58.9 | 9.86 | 58.0 | 1.000 | 72 | 1.82 / 2.54 | 143.5 | 1:44 | ok |
| b5_1_redo | 58d9509 | 5 t, s0 | (144.5) | - | - | - | 105.7 | 0.149 | 0 | 2.54 / 2.06 | 143.3 | 1:49 | DISCARD (4 of 24 arms, 119.7 fps) |
| a5_1_redo | c755607 | 5 t, s0 | 120.5 | 110.2 | 99.2 | 8.30 | 66.6 | 1.000 | 0 | 2.06 / 2.06 | 143.3 | 1:49 | ok |
| a15_2_redo | c755607 | 15 t, s100 | 107.9 | 92.8 | 79.7 | 9.27 | 58.0 | 1.000 | 72 | 2.06 / 2.85 | 143.5 | 1:55 | ok |
| b5_x | 58d9509 | 5 t, s0 | (131.4) | - | - | - | 102.8 | 0.531 | 0 | 3.17 / 2.61 | 143.4 | 1:41 | DISCARD (13 of 24 arms, 120.4 fps) |
| a5_x | c755607 | 5 t, s0 | 120.8 | 109.6 | 98.7 | 8.28 | 66.6 | 1.000 | 0 | 2.61 / 4.46 | 143.7 | 1:49 | ok |
| b5_y | 58d9509 | 5 t, s0 | 118.7 | 109.9 | 93.1 | 8.42 | 103.7 | 1.000 | 0 | 4.46 / 3.06 | 143.5 | 1:55 | ok |

The plan was 8 arms; 5 of 13 launches were covered by other windows part-way (a covered window stops drawing, the process loop keeps
running and reports 130-145 "fps"). That is the failure the gate exists for. Three extra reruns of the 5-tower board were needed
beyond the single planned rerun, because the "before" 5-tower arm was covered in all three of its first attempts.

### Verdict
- 15 towers, sanity 72 (clean arms only): before 60.8 and 78.4 fps (mean 69.6), after 101.5 and 107.9 fps (mean 104.7).
  **Gain +50% on the means** (+67% / +38% pairing by order); draw calls 182 -> 58; frame median 14.6 ms -> 9.6 ms (means). Even the worst
  after (101.5) beats the best before (78.4). The owner's target (at least +30%, about 40 fps in the old full-screen terms) is met.
  The spread between the two before arms (18 fps) is larger than between the after arms (6 fps); p1 is also better after (59-80 vs 54-64).
  The 6 + 21 valid arms of the discarded after runs (108.8, 108.3 fps) agree with the clean ones.
- 5 towers, sanity 0 (clean arms): before 118.7 (one clean arm; the valid parts of three discarded arms give 119.7, 120.4, and the 4-arm one 119.7),
  after 120.5 and 120.8. **No change (+1.5%)**, as expected: the board is light (66 vs 103 draws) and the frame time is bounded by something
  else at about 8 ms (about 120 fps in this window), not by the tower art. The fix does not hurt it, and p10 is about 110 in both.
- Caveats: a paused 1280x720 corner window at vsync off, not the full-screen window of LT-62/LT-150, so absolute numbers are not comparable
  with those notes; only before vs after here. Sanity is 72, not 100 (occult cap), the same in both arms. The 15-tower before arms
  differ by 18 fps between repeats; with n = 2 per side the +50% has a wide band; the worst pairing (lowest after 101.5 vs highest before 78.4) is still +29%.
