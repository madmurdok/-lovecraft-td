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

## Results (this run, 0.35.0 at 08bbf73)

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

## Web smoke at scale 0.5: BLOCKED
`scripts/export-web.sh` fails before exporting: the Godot 4.7.2 export templates are not installed
(`~/Library/Application Support/Godot/export_templates/4.7.2.stable/web_nothreads_{debug,release}.zip` missing).
`Board3D.WEB_SCALE` is 0.5 (the web default, LT-128 Q2), so no extra flag is needed once the export works.
Needs a decision: install the templates (about 1 GB download from the Godot GitHub release, sha512 check), then export, serve and smoke in a browser.
