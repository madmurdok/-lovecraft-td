# LT-224: rooms work, test gaps and controls

Audit of LT-220 (rooms core), LT-221 (no day timer, Shrine luck), LT-222 (Initiates), LT-223 (base
screen) against docs/design/LT-211-base-building.md §3-§7 and the ten existing suites. The sim side
(locks, hiring, annex cells, floors, dawn arrivals, reserves, no-timer luck, Initiates, sell_room)
is covered and its controls failed in the four verify slices. The gaps sit in the UI: the base
screen's embedded strips and annex side, and the HUD's luck button.

## Gaps (by risk)

| id | behaviour (spec) | implemented in | suite | frames |
|---|---|---|---|---|
| G1 | "Light the lamp (luck xN)" follows the Shrine built/sold with no day timer (§6) | ui/hud.gd:79-98 REFRESH_ON has no ROOM_BUILT/ROOM_SOLD; text at hud.gd:352-353 | base_screen_test | 5x |
| G2 | base beam/oil strip: its buttons act and it shows the new oil/level (§7, LT-223 Q1) | ui/base_screen.gd:289 `lighthouse.refresh()`; ui/lighthouse_panel.gd:46-51, 126-160 | base_screen_test | 5x |
| G3 | annex "+" filters the build list to its side, "any" rooms included (§7) | ui/base_screen.gd:417-423 _matches_filter, :510 _on_plus_pressed | base_screen_test | 5x |
| G4 | built annexes drawn land left, sea right; "any" joins the shorter side (§7) | ui/base_screen.gd:347-386 | base_screen_test | 5x |
| G5 | base People: beds line and Hire follow a room built while open (§4, §7) | ui/base_screen.gd:290 `people.refresh()`; ui/crew_panel.gd:52-55, 110-123 | base_screen_test | 5x |
| G6 | a room whose sanity reserve takes the cap to 0 warns on its row (§3.1) | sim/core/systems/room_system.gd:224-226; ui/base_screen.gd:444-445 | base_screen_test | 5x |

G1 is a likely bug, read from code: with no timer the HUD rebuilds its phase line only at
dusk/dawn/outcome, so after the Shrine is built the button still says x1.0 while the night gets
x1.8. A test for it fails on today's code: it needs a one-line production fix (add ROOM_BUILT and
ROOM_SOLD -> G_PHASE to the HUD's REFRESH_ON). Rooms ship off in this release.

The base screen's embedded LighthousePanel and CrewPanel are not registered views
(scenes/game.gd:163-175); BaseScreen._rebuild is their only refresh route, which is what G2 and G5
pin.

Not chosen: G7, annex "+" hidden when a side has no free cell (ui/base_screen.gd:403-414; low);
G8, HUD `_day_active` false without a timer (ui/hud.gd:359-360): reverting it changes nothing
visible (build_ticks_left stays 0, so on_stepped never rebuilds either way); only a white-box
assert on the private flag could fail. The visible part (no countdown) is pinned by
no_day_timer_test.

## Controls (6)

| # | gap | revert (must make the new test fail) |
|---|---|---|
| C1 | G1 | remove `SimEvent.Type.ROOM_BUILT: G_PHASE` from ui/hud.gd REFRESH_ON (after the fix) |
| C2 | G2 | delete `lighthouse.refresh()` in BaseScreen._rebuild (ui/base_screen.gd:289) |
| C3 | G3 | drop `or room.side == RoomsConfig.SIDE_ANY` in _matches_filter (ui/base_screen.gd:423) |
| C4 | G4 | swap the dir arguments of the two _place_annexes calls (ui/base_screen.gd:370-371) |
| C5 | G5 | delete `people.refresh()` in BaseScreen._rebuild (ui/base_screen.gd:290) |
| C6 | G6 | RoomSystem.would_drive_mad_room returns `false` (sim/core/systems/room_system.gd:226) |

All tests land in tests/base_screen_test.gd (frame-driven: 5 runs in the tests slice and in
verify). With one suite there is nothing to group across suites: each control is one
base_screen_test run, judged by exit 100 with its named test failed. If the G1 fix is not
approved, drop C1 and add C7 (G7: `_side_has_room` returns true) to keep six.

Full list with test sketches: scratchpad LT-224-gaps-full.md (S1 hand-back).
