# LT-150: focused FPS of release 0.35.0 vs the LT-62 baseline (measure slice S1)

Machine: Intel Iris Plus Mac, 8 cores. A multipass VM (qemu, not ours) keeps about one core busy; left running.

## Method
Same as LT-62 "After the fixes (S17)": `-s probe -- --seed=4242 --sanity=<0|100> --frame-stats --mute`,
boot-fit window (2356x1326 px, stretch 1.96), 180 s sampled (t = 10-190 s, waves 1-5), bot plays,
lighthouse HP pinned, window focused (focus share 1.00 in every arm). Arms interleaved 100, 0, 100, 0.
Load gate: wait for 1-min load < 25 (it was always far below). `uptime` before/after and `/usr/bin/time -p` per arm.
Probe: `docs/design/LT-150-probe.gd.txt` (the LT-62 appendix B probe trimmed of the patch-only section timers,
ported to the 0.35 API: `g.commands.*`, `BotPlacement.best_cell`, `SimEnums`). Deviation: occult towers are
LOCKED since LT-220 (room needed), so the bot skips them and builds rifleman/harpooner only (2 towers at
the end in every arm; LT-62 had 15 at sanity 100 and 5 at sanity 0 in the older round, S17 unknown).
The 0.35 board is the 3D board (b2); the old probe fields effects/phantom no longer exist. Tint time is not reported by this probe.

## Results, S1: LIGHT board (2 towers), 0.35.0 at 08bbf73 (weak evidence, see S2 below)

| run | sanity | fps med | p10 | p1 | >50 ms | >100 ms (ms) | draws avg | load before / after | real / user / sys (s) |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 100 | 54.9 | 38.8 | 21.2 | 30 | 2 (734) | 60.0 | 3.04 / 4.23 | 196.1 / 66.6 / 18.1 |
| 2 | 0 | 44.2 | 36.4 | 31.0 | 8 | 1 (213) | 67.9 | 4.23 / 4.76 | 200.1 / 76.4 / 21.9 |
| 3 | 100 | 57.6 | 41.6 | 32.5 | 4 | 1 (164) | 60.0 | 4.76 / 2.90 | 198.4 / 70.7 / 19.3 |
| 4 | 0 | 47.8 | 40.4 | 34.1 | 9 | 1 (179) | 68.1 | 2.90 / 6.46 | 196.4 / 74.1 / 22.6 |

Madness arms: madness state on 30-31% of frames (the bot's sanity recovers in day phases), screen pass visible 100%.

## Against the baseline (LT-62 S17, 2 repeats, same seed, load 4.6-7.9)

| sanity | baseline fps med (p10) | now fps med (p10) | change |
|---|---|---|---|
| 100 | 45.6 after-fix (44.7 mean before) (37.4) | 56.3 (40.2) | +11 fps |
| 0 | 42.6 (35.8) | 46.0 (38.4) | +3.4 fps |

Frames > 100 ms: 1-2 per run now, 1 per run in the baseline. The one-per-run first-shot stall (LT-62 item 2) was not isolated here.

## Verdict: OK, not regressed
Threshold: regressed means median fps more than 3 fps (about one run-to-run noise band, 1-2 fps in S17) below the baseline arm
or p10 below it by more than 5 fps. Both arms are above baseline. Caveats: the bot builds fewer towers than in LT-62 (2, occult locked), so
this is a light board; a full board and a strong-player madness run were not measured. Sanity 0 stays 8-10 fps below sanity 100 (was 2-3 in LT-62), mostly
the screen pass (draws 68 vs 60).

## S2: FULL board (tower count as in LT-62), 0.35.0

Probe changes: `--sandbox` (100000 gold), `--towers=N` (build stops at N), rooms sigil_room, library, lamp_shed,
tillinghast_lab built so the occult towers open; the placement driver is created fresh per call (S1 reused a stale
snapshot, so every second build hit an occupied cell: that was the real reason for 2 towers, not only LT-220).
Tower mix: 15 at sanity 100 = 12 rifleman + necronomicon_reader + resonator + elder_sign (occult capped by sanity cap >= 70, as in LT-62);
5 at sanity 0 = 2 rifleman + the same 3 occult. Baseline had 15 / 5 towers (LT-62 rows 15-16; its mix is not recorded).

| run | sanity | towers | fps med | p10 | p1 | >50 ms | >100 ms (ms) | draws avg | focus | load before / after | real / user / sys (s) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 100 | 15 | 19.2 | 16.9 | 9.7 | 2750 | 40 (4981) | 186 | 0.89 | 22.8 / 37.6 | 209.9 / 100.7 / 23.8 |
| 2 | 0 | 5 | 22.8 | 20.6 | 18.7 | 218 | 2 (248) | 102 | 1.00 | 23.3 / 9.1 | 203.8 / 71.2 / 18.1 |
| 3 | 100 | 15 | 18.5 | 16.5 | 13.9 | 3174 | 15 (1805) | 188 | 1.00 | 9.1 / 76.9 | 206.1 / 96.2 / 24.2 |
| 4 | 0 | 5 | 23.1 | 21.2 | 19.4 | 89 | 7 (1100) | 102 | 0.98 | 22.3 / 7.6 | 198.5 / 44.7 / 12.9 |

Baseline (LT-62 final round, 15 / 5 towers): s100 39.5-40.5 fps (p10 31-35), s0 37.5-39.3 fps (p10 28-34). S17 (light boards): 45.6 / 42.6.
Draw calls grow with the board: 60 (2 towers) -> 186 (15 towers) at sanity 100; 68 -> 102 at sanity 0 (5 towers).

Machine state: the load gate (<25) passed at 22-23 before runs 1, 2 and 4 (barely below the gate, other agents' work),
9.1 before run 3. Load after the runs reached 37.6 (run 1) and 76.9 (run 3): those two are disturbed (focus 0.89 in run 1, refocus 2). Runs 2 and 4 are the
cleaner pair (load after 9.1 / 7.6) and agree (22.8 / 23.1 fps), as do 1 and 3 (19.2 / 18.5), so the drop is not run noise. user CPU 45-100 s (S1: 67-76): varied with load.

### Verdict S2: REGRESSED on a full board (probable; confirm on a quiet machine)
By the threshold above (more than 3 fps below the baseline arm) both arms fail by a wide margin: sanity 100 -19 to -21 fps (about half),
sanity 0 -15 fps. The S1 "ok" came from boards of 2 towers and does not hold for a played board. Confounds: load 22-23 at the start of runs 1, 2, 4 and
the baseline's own different board mix. The gap is far beyond the load effect seen in LT-62 (medians moved ~2 fps with load 20 -> 118), and draw calls (186 vs ~60) point at per-tower
cost in the 3D board (aiming towers / figures / annex lighting added since LT-62). Suggested next step: a quiet-machine rerun plus a per-tower draw-call/frame-time
attribution on the 15-tower board (a perf task); the 2-tower board is fine.

## Web smoke at scale 0.5: BLOCKED
`scripts/export-web.sh` fails before exporting: the Godot 4.7.2 export templates are not installed
(`~/Library/Application Support/Godot/export_templates/4.7.2.stable/web_nothreads_{debug,release}.zip` missing).
`Board3D.WEB_SCALE` is 0.5 (the web default, LT-128 Q2), so no extra flag is needed once the export works.
Needs a decision: install the templates (about 1 GB download from the Godot GitHub release, sha512 check), then export, serve and smoke in a browser.

## Web smoke (S3): OK
- Templates: Godot 4.7.2 `Godot_v4.7.2-stable_export_templates.tpz` (1.28 GB) from the official GitHub release; sha512 matched `SHA512-SUMS.txt`
  (`ca4d71c4...b84079`); installed to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`. The "BLOCKED" note above is resolved.
- Export: `scripts/export-web.sh` (release, single-threaded): `build/web` 40 MB (`index.wasm` 39.5 MB, `index.pck` 1.5 MB). Scale: `Board3D.WEB_SCALE` = 0.5 (no flag needed).
- Served with `scripts/serve-web.py` (port 8060): html/js/wasm/pck all 200, wasm as `application/wasm`.
- Headless Chrome (`--headless=new`, SwiftShader WebGL, 40 s real wait): console shows Godot 4.7.2, WebGL 2.0 Compatibility renderer, single-threaded,
  "Config loaded: 10 towers, 5 enemies, 20 waves", "Run started". No script errors. Screenshot shows the 3D board, HUD, lighthouse and a "Loading..." label.
- Not measured: FPS (software GL, no GPU), so this is a load/run smoke only.
- Screenshot: `/private/tmp/claude-501/s/679991556572/scratchpad/LT-150/web-smoke2.png`.
