# LT-153: brushwork for game art (board, towers, monsters)

Status: design/analysis (LT-153/S1), 2026-11-29. No code changed in either repo; no tracker
tasks created. Pilot files: [LT-153/](LT-153/).

## 0. Short answer

brushwork 0.15.0 can already draw a **unit or tower sprite** that fits GDD §9a style 1
("shadow theatre": black silhouettes, light only from eyes and lanterns): Claude writes the
SVG, `brushwork validate`/`render`/`export` check it and give a transparent PNG at any size
list, and the composite shows it at 16/32/64 px, which is the game's scale (`BoardView.CELL`
= 40 px per cell). The pilot (rifleman L1 + Deep One, 2-3 iterations each) took minutes and
the renders are usable as style-test placeholders.

It is **not** a game-art pipeline yet. Its prompt, policy and composite are a logo's: one
square artefact per run, no set consistency, no palette lock, no in-game-context preview, no
parts for cutout animation, no tiles. The board (LT-149's procedural Voronoi islands) is out
of its reach entirely: that look is generated in the game, not drawn as an asset.

Recommendation: use brushwork as it is for the §9a **style test** sprites (option A below),
and decide on a brushwork "sprite set" mode only after the style test picks style 1 or 4.

## 1. Inputs read

- brushwork (`~/Projects/ClaudeProjects/brushwork`, `1c8296c`, CLI 0.15.0): README,
  REQUIREMENTS §1, §2, §4.2-4.7, ARCHITECTURE §8 (SVG pipeline), §14.1 (commands),
  EXTENSIONS §2 (other modes on the same core), `brushwork brief`, `render`/`export --help`.
  brushwork was not edited; no brushwork worktree was needed.
- lovecraft-td: `scenes/board/entity_layer.gd` (`_draw_tower`, `_draw_post`, `_draw_enemy`),
  `scenes/board/look_catalog.gd` (`builtin`, `derived_*_look`), `scenes/board/board_view.gd`
  (`CELL`), `data/looks.json` (empty), `data/towers.json`, `data/enemies.json`,
  GDD §9a (art pipeline), LT-64 §4 (ties to §9a).
- **LT-149 (art direction) was not available**: its worktree
  `.worktrees/lovecraft-td/LT-149` is still at `bfce335` with no
  `docs/design/LT-149-art-direction.md`. This note assumes only what the task brief says
  (Voronoi look, raised islands) and must be re-checked against LT-149 once it lands.

## 2. What brushwork does today

| Capability | State | Source |
|---|---|---|
| Loop: Claude writes SVG, CLI validates and renders, Claude critiques and revises | Plugin skill `/brushwork-logo` on the subscription; API path frozen since 0.13.0 | README, REQ §4.7 |
| API-free commands usable by any agent | `validate`, `render`, `zoom`, `export`, `brief`, `critique`, `ref add`, `work new` | ARCH §14.1 |
| SVG subset | shapes, paths, `linearGradient`/`radialGradient`, `clipPath`, `mask`, `use`, `opacity`; **no** `filter`/`fe*` (no blur glow), no `text`, no `image`, no `style` element | ARCH §8.1, `brief` |
| Canvas | fixed `viewBox 0 0 1024 1024`, square only | ARCH §8.1 |
| Render | resvg 0.48.1 in a bounded child process (4 s CPU budget, 1 GB RSS) | ARCH §8.2 |
| Critique composite | 1024 render on checker/light/dark, up to 4 reference images, 16/32/64 px on light and dark, 32 px ×4 nearest | ARCH §8.4 |
| Deliverables | `logo.svg` + `png/logo-N.png`, transparent, any `--sizes` list | `export --help`, REQ F19 |
| Styles | 7 shipped prompt-only presets (`engraving`, `flat-geometric`, `gradient-dimensional`, `ink-brush`, `line-icon`, `monogram-shapes`, `retro-badge`); user presets are `.md` files, no code change | `brushwork styles`, REQ F10 |
| References | up to 4 images, "same style, never trace" | REQ F16 |
| Replay / inspect | deterministic re-render of a WORK | REQ F20, F24 |
| Planned, not built | icon-set, illustration, pattern/texture (3×3 seam preview), pixel-art modes; paint mode (Python brush kit, raster) | EXTENSIONS §2, REQ §1 |

## 3. What the game needs

Current drawing: every figure is procedural `CanvasItem` drawing. A tower is a dark plate,
a 16 px glyph letter in its attack colour, level pips and a lit/shadowed corner dot
(`_draw_tower`); a rifleman post is small stick figures with muskets (`_draw_post`); an
enemy is a 0.25-cell circle (10 px radius at `CELL` 40) with markers, ring, flicker double
and HP bar (`_draw_enemy`). `LookCatalog` keys looks by attack kind and has an empty
`data/looks.json`: there is no texture path anywhere yet. So sprites need an LT-side seam
before any asset can be shown in the game.

| Need | Count / size | brushwork today |
|---|---|---|
| Tower sprites | 10 towers (`rifleman`, `harpooner`, `elder_sign`, `necronomicon_reader`, `dynamite_crew`, `coast_battery`, `searchlight`, `resonator`, `silver_key`, `summoning_circle`); GDD §9a plans 4 looks each (L1, L2, L3a, L3b) = up to 40 | One per run. 40 runs with no shared style anchor except a preset and refs |
| Enemy sprites | 5 (`cultist`, `hybrid`, `deep_one`, `night_gaunt`, `shoggoth`); a fake must be indistinguishable from the real one | One per run; fine for a single look |
| Display size | about 40-64 px on screen (1 cell = 40 px; the angled view scales figures), so a 64-128 px texture, maybe ×2 for zoom | `export --sizes 40,64,128,256` works; the composite already shows 32/64 px |
| Transparent background | required | Yes (RGBA PNG) |
| Format into Godot 4 | PNG, or SVG (Godot imports SVG by rasterising it at import time with a scale option; gradients survive) | Both: the validated SVG is a small, plain subset |
| Anchor / pivot | feet or base centre at the cell anchor (`tower_anchor`, `body_anchor`) | No notion of an anchor; the art floats in a square, the agent must place it by convention |
| One style across all | palette, light direction, rim light, line weight, proportions shared by ~45 sprites | No set mode, no palette lock, no "compare with the others" composite |
| Readability in context | under night `CanvasModulate` (~0.3), fog, sanity shaders, on the board's ground colours | Composite shows light/dark only, not the board or the night tint |
| Animation | GDD §9a: cutout (Skeleton2D) walk + death; parts as separate images | No parts export; `export` flattens. Named `<g>` groups could be split by a small script, but nothing does it |
| Normal maps (Laigter) | per sprite, optional | Out of scope; Laigter works on any PNG |
| Board / tile fills | LT-149: Voronoi islands, raised; generated maps | Not a fit: the shapes are procedural. At most fill textures (water, stone, grass), which need the unbuilt pattern mode (seam preview) |
| UI icons (~20) | 16-32 px | Strong fit: this is what logo mode is tuned for |

## 4. Pilot (rifleman L1 + Deep One, the GDD §9a style-test pair)

Driven through the API-free CLI by this agent (the same commands the `/brushwork-logo`
skill calls), not through the skill itself, so no brief dialog and no subscription bench run.
Style: GDD §9a style 1, black silhouettes, warm lantern on the tower, sickly green eyes on
the monster, a cold rim light so the black shape survives on a dark board.

| Asset | Iterations | What changed | Result |
|---|---|---|---|
| Rifleman L1 | 3 | 1: figure on a sandbag ring, lantern glow (radial gradient), rifle floating above the arm. 2: rifle joined to the arm, rim light, scaled up; a stray rim stroke on the hat and the muzzle flash clipped at the edge. 3: stray stroke removed, scale reduced; the muzzle flash is still cut at the right edge | Reads at 64 px (lantern + rifle line); at 32 px only the lantern dot and base read |
| Deep One | 2 | 1: hunched fish-man, dorsal fin, gills, glowing eyes; body almost lost on dark. 2: green rim light, scaled to fill the canvas | Reads at 32-64 px on light; on dark mainly the eyes and the rim read, which is the intended style 1 behaviour |

Files: [rifleman-l1.svg](LT-153/rifleman-l1.svg), [rifleman-l1-256.png](LT-153/rifleman-l1-256.png),
[rifleman-l1-40.png](LT-153/rifleman-l1-40.png),
[rifleman-l1-iter1-composite.png](LT-153/rifleman-l1-iter1-composite.png) (the critique view);
[deep-one.svg](LT-153/deep-one.svg), [deep-one-256.png](LT-153/deep-one-256.png),
[deep-one-40.png](LT-153/deep-one-40.png), [deep-one-iter2-composite.png](LT-153/deep-one-iter2-composite.png).

Cost and time. Machine state at the time: `uptime` load averages 522-550 (1 min), i.e. a
heavily loaded machine. Per CLI call, `/usr/bin/time -p`:

| Call | real s | user s | sys s |
|---|---|---|---|
| `validate` (2 calls) | 6.3-12.4 | 1.2-1.9 | 0.2-0.4 |
| `render` (5 calls) | 5.5-17.0 | 2.1-3.5 | 0.4-0.7 |
| `export` (3 calls) | 2.5-5.7 | 1.5-2.3 | 0.3-0.5 |

`real` is 2-6× `user`+`sys`: the calls were waiting for CPU under load, not doing heavy
work (user+sys 1.4-4.2 s per call, the floor on an idle machine). Ten CLI calls came to 81 s `real`
in total; the agent's own SVG writing and image review was the larger part of the roughly
5 minutes of wall time. Token cost is part of this slice's session (subscription), not
measured separately; each composite read is about 2.3K visual tokens (ARCH §8.4).

What the pilot shows:

1. The silhouette style is cheap to hit in SVG and keeps its identity at 40-64 px. The
   in-game figures are tiny, so the detail a painted style would need is wasted.
2. The 1024 square with free placement wastes canvas and gives no anchor: both assets
   needed a hand `transform` to fill the frame, and the muzzle flash still clips.
3. "No filter" means glows are radial gradients, which look fine; real bloom would come
   from the game's lighting/HDR anyway (colours over 1 in `entity_layer.gd`).
4. The composite judges a logo (light vs dark, tiny sizes). It never shows the sprite next
   to its siblings, on the board, or under the night tint, which are the three checks that
   matter for game art (GDD §9a criteria).
5. Consistency between the two came only from the agent remembering its own choices
   (palette, rim width, ground shadow). Across 45 sprites and several sessions that will
   drift without a style preset and a reference sheet.

## 5. Gaps

| # | Gap | Side | Weight |
|---|---|---|---|
| G1 | No sprite style preset (game silhouette, rim light, palette, ground shadow, feet-anchor convention) | BRU (a user preset `.md` needs no code) | Small, high value |
| G2 | No set consistency: no composite of the new sprite next to the already-accepted ones | BRU | Medium; the main gap for 45 sprites |
| G3 | No context preview: sprite on a game background image at game scale, with a dark tint | BRU (a `--backdrop PATH` / tint option on `render`) | Small-medium |
| G4 | Square 1024 only, no anchor/pivot or trim | BRU (policy) + LT (import convention) | Small if solved by convention ("feet at y=920, centred") |
| G5 | No parts export for Skeleton2D cutout | BRU (export named `<g>` layers as separate PNGs + offsets) | Medium; only if cutout animation stays the plan |
| G6 | No tile/pattern mode | BRU (EXTENSIONS §2 pattern row) | Medium; low value while the board is procedural |
| G7 | The game has no texture path for figures (`looks.json` has colours and markers only) | LT | Medium: sprite field in `looks.json`, `draw_texture` in `_draw_tower`/`_draw_enemy`, keep markers/HP bar/flicker on top, fakes share the real look |
| G8 | The style test (GDD §9a) is not scheduled; LT-149 art direction not yet written | LT | Decision, not work |
| G9 | AI-assisted art must be disclosed on Steam (GDD §9a) | LT | Note only |

## 6. Options

| Option | What | Benefit | Risk |
|---|---|---|---|
| **A. brushwork as is, for the style test only (recommended now)** | A user style preset (`lovecraft-silhouette.md`), then the existing skill/CLI draws the style-test pair (Deep One, rifleman L1) and maybe 2-3 more enemies; LT adds the sprite seam (G7) and shows them in the running game | No brushwork code; answers the open GDD §9a question (does style 1 work in the real game, under fog and sanity shaders) before any bigger investment | Square/anchor handled by hand; consistency is manual; a style test of AI-drawn SVG may undersell style 2/4, which SVG cannot do |
| B. A brushwork `sprite` mode (set-aware) | New `Mode` with its own `SvgPolicy` (anchor line, trim), a set composite (new sprite beside accepted ones), backdrop/tint preview, parts export | Fixes G2-G5 for all ~45 sprites and any later game | Medium BRU work before we know style 1 wins; it extends a product whose owner direction is "logo plugin" (REQ 0.13.0) |
| C. No brushwork for game art; hand art or another source (GDD §9a: Krita, artist, asset packs) | Keep brushwork for UI icons only, where it already fits | No new tooling; painterly styles (2, 4) possible | Costs the owner's or an artist's time; the silhouette style, which brushwork does well, would be drawn by hand anyway |

Board: under all three options the board stays procedural (LT-149, Voronoi islands drawn
by the game). brushwork could later supply fill textures (G6), but that is not worth a
task until LT-149 says the islands need textures rather than flat fills and light.

## 7. Proposed tasks (not created)

lovecraft-td (LT):

| Title | Why | Size |
|---|---|---|
| Sprite seam for figures: optional `sprite` in `looks.json`, drawn by `_draw_tower`/`_draw_enemy` with markers, HP bar, flicker and the lit/shadow tint on top; fakes use the real look | G7: without it no drawn asset can be seen in the game; also needed for options B and C | M |
| GDD §9a style test, style 1 pass: Deep One + rifleman L1 from brushwork (pilot files as the start) in the running game, three sanity states, ×1/×2 | G8: the GDD's own gate before final art; uses LT-149's board | S-M (after the seam and LT-149) |
| Sprite import convention: canvas, anchor (feet/base line), export sizes (64/128), SVG vs PNG import settings | G4 on the LT side; one page in the GDD | S |
| Record the art-source decision and Steam AI disclosure in GDD §9a | G8, G9 | S |

brushwork (BRU):

| Title | Why | Size |
|---|---|---|
| User style preset `lovecraft-silhouette` (or a generic `game-silhouette` shipped preset) | G1: consistency across sessions at zero code cost | S |
| `render --backdrop PATH [--tint COLOR]`: the composite shows the artefact on a supplied background at a supplied scale | G3: the in-context check game art needs; also useful for logos on a site mock | S-M |
| Set composite: `render --sibling PATH...` shows accepted artefacts beside the new one at the same scale | G2: the main consistency gap for asset sets (also the EXTENSIONS icon-set row) | M |
| Sprite mode (`SvgPolicy` with anchor line and trim, parts export of named `<g>` layers) | G4, G5; only if option B is chosen after the style test | L |
| Pattern/texture mode with 3×3 seam preview (EXTENSIONS §2) | G6; only if LT-149 needs drawn fills | M |

## 8. Decisions for the owner

1. **Use brushwork for the style test now (option A)?** Recommended: yes, with only the
   style preset; defer B until the style test picks style 1 or 4. Risk: the test then
   compares an AI-drawn SVG silhouette against styles that SVG cannot draw.
2. **Which brushwork improvements, if any, before the style test?** Recommended: only
   `--backdrop/--tint` (small, makes the critique see the game's night); the set composite
   and sprite mode wait. Risk: two more style-test sprites drawn without set comparison.
3. **Board art:** keep it procedural per LT-149 and out of brushwork's scope. Recommended:
   yes, revisit after LT-149 lands. Risk: none known; this note did not see LT-149.

## 9. Owner decisions (2026-11-29)

1. Art source for the style test: "B: режим sprite в brushwork". The sprite mode (anchor line,
   trim, parts export) is built in brushwork before the style test, not deferred.
2. brushwork work before the style test: "backdrop + сравнение с набором" (`--backdrop/--tint`
   and the `--sibling` set composite).
3. Board art, owner's words: "LT-149 нам выберет только примерные острова, а окончательный
   дизайн - нуждается в отрисовке. Так что режим тайлов, возможно после того как мы утвердим
   форматы карт - можно будет спарсить острова в тайлы/спрайты и доработать их в брашворке".
   So the board is not procedural-only: after the map formats are approved, islands are exported
   from the game as tiles/sprites and refined in brushwork (tile/pattern mode). Both the export
   (LT) and the tile mode (BRU) wait on the map-format decision.
