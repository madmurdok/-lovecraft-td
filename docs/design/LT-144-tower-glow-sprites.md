# LT-144: tower glows as additive sprites (slice S1, prototype + before/after)

Status: design note. No production code changed. The prototype lives uncommitted on the
throwaway branch `proto/LT-144-glow-sprites` (worktree `.worktrees/lovecraft-td/LT-144-proto`,
off `release-0.17.0` @bfce335), never merged.

Source: LT-142 §6.1 #3 and §6.2 point 6. Owner answer on LT-142 (2026-11-28), verbatim:
"Сначала скриншоты до/после (Recommended)".

Build: Godot 4.7.2 stable, GL Compatibility, Intel Iris Plus (OpenGL 4.1), boot-fit window
2400x1350 px, `--sandbox --seed=4242`, 16 towers (rifleman, harpooner, dynamite crew, coast
battery, searchlight; no sanity-reserving tower, so "high" stays lucid), wave 1 called, full
night (`lighting.night = 1.000`), sim paused for the shot.

Tags as in LT-142: [R] read in the repo, [M] measured here, [I] inference, [O] opinion.

## 1. What the prototype does

- `--glow=sprites` (proto flag, user args) replaces the per-tower `PointLight2D`s with one
  `TowerGlowLayer` (`Node2D`, child of `Lighting` right after `SeaFog`): one
  `draw_texture_rect` per tower of the existing radial glow texture (`Lighting._glow_texture`,
  256 px, `LightLook.GLOW_STOPS`), rect = 2 x `TOWER_LIGHT_CELLS` across (the same size as the
  light), `CanvasItemMaterial` with `BLEND_MODE_ADD` and `LIGHT_MODE_UNSHADED`. [R, proto diff]
- Colour: `TOWER_LIGHT_COLOR x TOWER_LIGHT_ENERGY x night x SPRITE_GAIN` set as the layer's
  `modulate` in `_apply_night`; `SPRITE_GAIN = 0.4` was picked by eye against the light arm
  (the light multiplies the surface colour; an additive sprite cannot, so the gain stands in
  for a typical tile albedo of ~0.35-0.5). `--glow-gain=<f>` overrides it.
- The layer redraws only when a tower point changes (build, sell, lift). No cap: every tower
  glows (the lights stop at `MAX_TOWER_LIGHTS = 12`, `scenes/lighting.gd:27`).
- `tower_light_cells()` returns the sprite points, so b2's `FigureLight` CPU tint of the
  upright figures (`scenes/board/figure_light.gd:95`) keeps working, now for all towers.
- Kept as real lights: beams, lighthouse glow, flare (and the LT-92 warm-up light).
- Under b2 the layer sits in `GroundRoot`, i.e. inside the board SubViewport under its
  `CanvasModulate`, like the lights it replaces.

The probe (throwaway `-s` script in the session scratchpad, not committed) boots
`main.tscn`, builds, calls the wave, waits for full night, records 5-8 s of frame intervals,
counts lights and saves the window image. Every window ran with `-- --mute`.

## 2. Light count per item, before / after [M]

Every board layer (MapLayer, SeaFog, the three GroundLayers; in the flat view also
EntityLayer, FxLayer, OverlayLayer) is one board-sized canvas item, so each of them gets
every light whose rect meets the board (LT-142 §2.4). Counted from the scene at full night,
16 towers, same in all 16 runs:

| | Before (lights) | After (sprites) |
|---|---|---|
| Visible `PointLight2D` | 14 (12 towers + LighthouseGlow + Beam0) | 2 (LighthouseGlow + Beam0) |
| Lights per board-sized item (per-pixel loop length) | 14 | 2 (3 while a flare burns) |
| Towers with a glow | 12 of 16 (cap) | 16 of 16 |
| Upright figures (b2) | CPU tint from 12 lamps | CPU tint from 16 lamps |
| Draw calls, median per run | 178-197 | 184-201 |

Draw calls: the sprite layer adds one batch; the run-to-run spread (enemy count 2-5) is
larger than that, so the counts are the same within noise. The map and fog are already
one mesh each (LT-143), hence ~185, not LT-142's 2087.

## 3. Frame time [M, weak]

The machine was saturated by other agents during the whole run: load1 **281 at the start,
558 at the peak, 485 at the end** (`uptime` before every run, in the session's
`lt144/run/summary.txt`). `/usr/bin/time -p` per run: **real 30-66 s against user 11-15 s and
sys 2-4 s**, so each process was waiting (not computing) for half to three quarters of its
life. Window focus share ranged 0-100 % between runs.

Median frame interval (ms) per run, sanity 100, vsync off; three runs per arm, interleaved:

| Arm | Run 1 | Run 2 | Run 3 | Median of runs |
|---|---|---|---|---|
| flat, lights | 63.2 | 66.9 | 92.3 | 66.9 |
| flat, sprites | 46.8 | 70.4 | 91.9 | 70.4 |
| b2, lights | 105.9 | 134.3 | 57.9 | 105.9 |
| b2, sprites | 198.1 | 105.8 | 105.5 | 105.8 |

Sanity 10 (one run each): flat 72.0 lights / 69.3 sprites; b2 120.2 / 109.7.

**Reading: no measurable difference under this load; the spread within an arm (2-3x) hides
any effect.** This does not show the change is useless: LT-142 already could not tell
draw-call cost from lit-fill cost on this machine. What is firm is the mechanism: the
per-pixel light loop of every board layer drops from 14 to 2 iterations [M for the count,
S in LT-142 for the loop]. A quiet-machine A/B (focused, load1 < 15) would settle the gain;
the owner dropped that gate in LT-142 ("Нет, сразу чинить").

## 4. Before / after screenshots [M]

1200 px wide, downscaled from 2400x1350, JPEG q85. Same seed and build order; the beam angle
and enemy positions differ slightly (the sim ran on wall time until the pause).

| View, sanity | Before (lights) | After (sprites) |
|---|---|---|
| flat, 100 (lucid) | ![](LT-144/flat_s100_lights.jpg) | ![](LT-144/flat_s100_sprites.jpg) |
| flat, ~12 (fraying) | ![](LT-144/flat_s10_lights.jpg) | ![](LT-144/flat_s10_sprites.jpg) |
| b2, 100 (lucid) | ![](LT-144/b2_s100_lights.jpg) | ![](LT-144/b2_s100_sprites.jpg) |
| b2, ~12 (fraying) | ![](LT-144/b2_s10_lights.jpg) | ![](LT-144/b2_s10_sprites.jpg) |

What differs, by eye [O]:

1. **All 16 towers glow** in the sprite arm; in the light arm 4 towers (the last built) stand
   dark. This is the most visible change and a gameplay-readability gain.
2. **Ground pools look alike** in size and warmth. The light pool is a touch more saturated
   on the sand path (it multiplies the tile colour); the sprite pool is a flatter, paler
   yellow, a little stronger on dark grass and on water edges.
3. **Tower plates.** Lights saturate a plate's own colour (a yellow D glows yellow-orange);
   the sprite washes the plate with the same pale warm tint, so plates near a tower look
   slightly paler and less colourful. In the flat view the upright letters are no longer lit
   by tower glows at all (the sprite layer lies on the ground, under the upright layers);
   the light arm lit them. Under b2 nothing changes for upright figures: `FigureLight` tints
   them on the CPU either way.
4. **Sanity screen** (chromatic split at fraying) applies the same to both: it is a screen pass
   after the board.
5. **Enemies walking past a tower (flat only):** with lights they brighten near a tower;
   with sprites they do not (they draw above the glow). Not visible in these stills (the
   enemies were still at the spawn); expect it in play.

## 5. Fit with the art direction (LT-149)

The LT-149 note (`docs/design/LT-149-art-direction.md`) did not exist when this was written
(the LT-149 worktree had only screenshots under `docs/design/LT-149/`, no note). So the fit
is not checked. What any direction will meet [I]: the sprite glow is a texture, so a painted
or stylised glow (lantern rays, a flicker frame, a per-tower tint) is a texture swap in the
same atlas, which real lights do not offer; the cost is that it can never reveal a surface's
own colour the way a light does.

## 6. Options for the owner

| # | Option | Benefit | Risk |
|---|---|---|---|
| A **(Recommended)** | **Ship sprite glows as in the prototype** (one additive layer on the ground, real lights kept for beams, lighthouse glow, flare) | per-pixel light loop 14 -> 2 on every board layer, in the flat view and inside the b2 SubViewport; the 12-tower cap goes, every tower glows; a glow becomes art (atlas) | flatter, paler pools and plates than lights; in the flat view upright figures are no longer brightened by tower glows; fps gain unmeasured on this loaded machine |
| B | Sprite glows plus a flat-view figure tint (reuse b2's `FigureLight` for the flat view too) | as A, and figures near towers brighten in both views, one lighting model for figures | more work (FigureLight under the flat view: a per-figure CPU tint), and the flat view goes away for desktop in LT-148 anyway |
| C | Keep `PointLight2D` tower glows | look unchanged, no work | 14 lights per board pixel stay, also in the b2 SubViewport where LT-142 §6.2.6 says they cost per SubViewport pixel; the 12-light cap keeps leaving towers dark |

Recommendation: **A** [O]. The look change is small and partly a gain (no dark towers);
B's extra only matters for the flat view, which LT-128/LT-148 retire on desktop. If the
paler plates bother, the gain (`SPRITE_GAIN`) or a per-tower tint is a constant, not a
redesign.

**Owner decision (2026-11-29):** "A: спрайты как в прототипе (Recommended)".

## 7. Draft production task (if A wins; not created in the tracker)

**Title:** Tower glows as one additive sprite layer (drop per-tower PointLight2D)

**Scope:**
- `scenes/lighting.gd`: replace `_tower_lights` / `_sync_tower_lights` with a
  `TowerGlowLayer` (one `draw_texture_rect` per tower from one texture,
  `CanvasItemMaterial` ADD + UNSHADED), drawn after `SeaFog`; colour from
  `LightLook.TOWER_LIGHT_COLOR x TOWER_LIGHT_ENERGY x night x` a new `LightLook` gain
  constant; redraw on point change only; delete `MAX_TOWER_LIGHTS`.
- `tower_light_cells()` reads the sprite points (FigureLight unchanged).
- Glow texture as a small atlas (one region today), so later art drops in.
- Update the class doc comment of `Lighting` (no more "one small light per tower").

**Tests to change** [R]: `tests/lighting_test.gd` (`_tower_lights` follow build/sell,
`test_tower_lights_are_capped` becomes "every tower glows", the warm-frames test's loop over
tower lights), `tests/board_view_test.gd:341` (tower light position -> sprite point).
New: the layer draws one texture rect per tower and none by day; night scales its colour.
Controls: revert the cap removal and the day/night scaling; each must fail a test.

**Out of scope:** beams, lighthouse glow, flare (stay lights); flat-view figure tint
(option B); fps claims (no quiet-machine gate, owner decision on LT-142).

**Verify:** before/after screenshot pair at night, flat and b2 (`-- --mute`), plus the
light count (2 visible lights at night without a flare).

## Appendix: reproducing

Proto diff: `git -C .worktrees/lovecraft-td/LT-144-proto diff` (64 lines in
`scenes/lighting.gd`). Probe: `godot --path . -s <probe>.gd -- --mute --sandbox --seed=4242
--view=<flat|b2> --sanity=<100|10> [--glow=sprites] --towers=16 --measure=<s> --shot
--out=<dir> --tag=<name>`, each under `/usr/bin/time -p` with `uptime` logged before it.
