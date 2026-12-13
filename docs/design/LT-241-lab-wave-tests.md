# LT-241: Python lab suite wave failures (diagnosis)

Slice S1, diagnosis only. Branch `fix/LT-241-lab-wave-tests` on `release-0.27.0` (0b5351a).

## 1. The suite today

Command (from `tools/balance/README.md`, "Tests"):
`python3 -m unittest discover -s tools/balance/tests`

| Run | Result |
|---|---|
| Fresh worktree, no `.godot/` | 106 tests, **6 failures**, all in `test_promote_map.py` (`CheckMapCliTest` x2, `PromoteMapTest` x4) |
| Same worktree after `Godot --headless --path . --import` | 106 tests, **OK** (123 s; load avg 234, `user 21.5 / sys 20.6 / real 124.6`) |

The two wave tests from 0.25.0 do not fail any more.

## 2. Causes

### 2.1 The 0.25.0 wave failures: stale expectations, already fixed by LT-236

I reproduced both at cb1a178 in a throwaway worktree (now removed), then ran the two test
classes at each commit that touched `data/waves.json`, the lab wave files or `test_balance.py`:

| Commit | Task | `ShippedMapVariantTest.test_waves_are_data_waves...` | `ShippedTwoFrontVariantTest.test_shipped_waves_are_data_groups...` |
|---|---|---|---|
| 726043c^ | | pass | pass |
| 726043c | LT-184 (ships owner's flood numbers in `data/waves.json`) | **FAIL** (flood block, extra deep_one group) | **FAIL** (groups differ) |
| 8587b17, 058944f | LT-184 (shipped waves get `route`) | FAIL | FAIL |
| ff4bf5f, 554ad2e | LT-198 (wave sides, rifts, enemy fronts) | FAIL | FAIL (`'sea' != 'land'`) |
| cb1a178 | 0.25.0 | FAIL | FAIL |

Both tests compared the lab files (`tools/balance/maps/small_s1.waves.json`,
`two_front_s1*.waves.json`) with **today's** `data/waves.json`. Since LT-184 (726043c) and then
LT-198, the shipped waves changed on purpose, while the lab files stayed exports of the older
waves. So the cause is **stale test expectations, not a regression**. The suspicion in the task
(LT-198) is half right: LT-184 broke them first, and LT-198 changed the reason they failed.

Already fixed in 55d9982 (LT-236, "lab tests use the LT-198 waves"), which is in
`release-0.27.0`:
- `test_waves_are_data_waves...` now compares against the frozen fixture
  `tests/fixtures/lab_waves_lt198.json` (side/rift dropped, routes cycled).
- `test_shipped_waves_are_data_groups...` was removed. It duplicated the gdUnit byte pin
  `export_map_test.test_two_front_lab_files_are_the_exporters_output_and_load`.

LT-218 (65f696f, 20 waves) and the waves 1-10 smoothing (a66aa4c) changed only `data/waves.json`.
Because the tests now read the fixture, those changes do not affect them (they pass at HEAD).

### 2.2 The 6 `test_promote_map.py` failures: environment, not code

`PromoteMapTest.setUp` copies the repo (including `.godot/`) into a temp project and runs
Godot scripts there. `CheckMapCliTest` runs `check_map.gd` on the repo. Without an imported
project, the global class cache (`.godot/global_script_class_cache.cfg`) is missing, so the
`class_name` types are unknown. The log shows `Parse Error: Identifier "IslandArt" not declared`
and `Could not find type "GenMap"/"MapDef"/"MapGenParams"`. A fresh git worktree has no
`.godot/` (it is gitignored), so these tests fail there and pass in an imported checkout.
`scripts/test.sh` re-imports when the cache is missing or stale. The Python suite does not.

## 3. Proposed fix (edit map for a sonnet slice)

The wave tests need **no change** (already fixed by LT-236, green on `release-0.27.0`).

Optional hardening, so a fresh checkout does not report 6 false failures:

- `tools/balance/tests/test_promote_map.py`: add a module-level helper that, once per run,
  imports the project at `REPO` when `REPO/.godot/global_script_class_cache.cfg` is missing.
  It runs `[GODOT, "--headless", "--path", REPO, "--import"]` with a timeout (e.g. 600 s),
  ignores the exit code, then checks the cache file exists. Call it from `setUpClass` of
  `CheckMapCliTest` and `PromoteMapTest` (before `PromoteMapTest.setUp` copies `.godot`).
  If the cache is still missing, `self.fail` with a message naming the import command, so
  the failure no longer looks like a parse error. This mirrors `scripts/test.sh` lines 70-81.
  Staleness detection (newer `.gd` files) is not needed here.
- `tools/balance/README.md`, "Tests": one line saying the suite needs an imported project
  (`Godot --headless --path . --import`) or does it itself on the first run.
- Control: delete `.godot/` in a throwaway worktree. The suite must be green with the
  helper, and the 6 tests must fail with the helper reverted.

No owner decision is needed: both causes are clear, and the hardening is test-only.
