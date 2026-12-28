# BRU-165/S6: kit spec for the day lighthouse screen (approved by the owner 2026-12-27)

Supersedes `docs/design/LT-226-cutaway-art.md` section 3.
No tunnel to the grotto and no passages between underground rooms for now (owner).
Reference pictures: `mocks/u_day@2x.png` (day 4), `u_yith@2x.png`, `u_other@2x.png` (all built, buyers present).
Layout units are screen px at 1280x720; art is painted at 3.5 art px per screen px (sky, sea, cliff: 2).

## Slots (17)

| Slot | Count | Clear box w x h | Rooms allowed |
|---|---|---|---|
| Tower floor (4-6 open) | 6 | 98 (floor 1) to 81 (floor 6) x 50, right of the stair | any but sea rooms; Watch gallery pinned to the top today |
| Big house, 2 x 2 (no stair, owner 2026-12-27) | 4 | 142 x 61 | any but sea rooms |
| Lean-to, 2 floors | 2 | 119-122 x 61 | any but sea rooms |
| Lean-to attic | 1 | 74 x 50, roof slopes down to the right | any but sea rooms |
| Underground row | 3 | 132 x 53 (the one below the tower: a ladder at the left wall, clear width 110, centre 10 px right of the room's) | any but sea rooms |
| Water hut | 1 | 106 x 64 | Boathouse or Gun yard only (owner: "Только морские (Recommended)") |

The grotto is not a slot: it holds the smugglers. One sea room at a time: the player picks.

## Room = layers, no walls

`assets/rooms/<id>/main.png`: the object that names the room; must read in the smallest slot
(74 x 50 screen px, 259 x 175 art px), standing on a common floor line, transparent around it.
Small items: see the wide / tight slot rule at the end (replaces the old props.png rule).
`assets/rooms/<id>/person.png`: the room's person, shown only when somebody lives there.
Walls, floor and stair belong to the slot, so any room fits any slot.

| Room id | Main object | Person | State |
|---|---|---|---|
| keepers_quarters | bunk + stove | keeper with rifle | done |
| library | bookcase + glowing grimoire | - | done; glow still painted by the mock |
| ritual_chamber | altar with candles | robed cultist | done |
| sigil_room | big stone with a carved five-pointed star | - | done |
| watch_gallery | big brass binoculars on a tripod + signal flags | - | done |
| tillinghast_lab | resonator machine with glowing tubes | - | done |
| shooting_range | round target + rifle rack | - | done |
| shrine | small stone idol with offerings | - | done |
| powder_store | powder kegs + dynamite crates | dynamiter | done |
| lamp_shed | big spare lamp lens + oil cans | - | done |
| observatory | brass orrery / star globe | - | done |
| boathouse | rowing boat on trestles + harpoons | harpooner | done |
| gun_yard | naval gun on a mount | gunner | done |

## Buildings, scenery, visitors

| Picture | State |
|---|---|
| tower closed, tower cut, big house, lean-to, water hut, grotto | done |
| underground rooms: `underground_a`, `_b`, `_ladder` | done, drawn by `pieces.py` |
| day backdrop: sky, sea, cliff | done, Python drawing code |
| boarded-up slot, padlock, plus | done, drawn by `pieces.py` |
| smugglers' boat with crew (grotto) | done |
| Yith visitor in the time window | done |
| Nodens' messenger | done, `envoy.py` + trace |

## Screen layers, back to front

Each layer is its own file, so the background stays fixed and later ideas (visible passages,
other seasons, new buildings) are added as a layer without repainting anything.

1. sky  2. sea  3. cliff (solid rock)  4. grotto  5. boat and other visitors in the grotto
6. underground room shells  7. passages: empty today, reserved  8. houses, hut
8a. rift crack, or open rift, ledge, Yith  9. tower
10. room main + props  11. people  12. locks, boards, "+", names  13. flying visitors

## Generator run for S7

15 subjects (10 rooms, 3 people, boat with crew, Yith) x 24 sketches = 360 pictures.
Trial: 144 pictures in 13 minutes, about 0.25 $ (estimate, not measured), so about
33 minutes and 0.6 $ (extrapolated); ceiling 1 $.
Then: owner picks one of each -> trace -> paint program -> size check in the smallest slot.

## Game work needed (separate task)

Slots named above, any room in any slot, underground and attic slots, sea rooms only in the hut.
Today rooms.json ties each room to a tower floor or an annex side.

## Changes after the first check (2026-12-27, owner)

- Small items: "Разделить на слои". Eight rooms are cut into items (`room_items.json`: box of each item in the
  whole picture; `trace/<room>__<item>/`). Wide slot (big house, lean-to floors, plain underground rooms): items stand
  apart, up to 15 px between them. Tight slot: the whole picture `trace/<room>/` if it fits at full height, else the main item only.
  sigil_room, shrine and ritual stay one object. boathouse and gun_yard live only in the hut and stay whole.
- The Yith stands on a rock ledge in a time rift by the lantern gallery: `layers/rift.png`, `rift_ledge.png`;
  closed state `rift_crack.png` ("Сперва трещина а потом разлом"). Rift and ledge go behind the tower, after the houses.
- Buyers come when picked in the side panel: smugglers' boat in the grotto, the Yith in the rift, Nodens'
  messenger left of the tower. Otherwise: empty grotto, crack, empty sky. Any number of buyers a day, no evening phase.
- Nodens' messenger (accepted 2026-12-27, "Да, принимаю (Recommended)"): `envoy.py` -> `trace/nodens_envoy/`. The enemy
  night-gaunt mirrored (he comes from the left), silver collar, trident spear in the hand, patched leather sack of relics.
  117 px high on the screen (1.5x the first version), left of the gallery.
- Current mock: `mocks/final11.py` -> u_day, u_yith, u_other.
- The room under the tower has a narrow ladder and a hatch instead of the big stair ("Узкая у стены (Recommended)", 2026-12-28).
  `layers/underground_stair.png` is no longer used.
- Rift files are cropped and at 3.5 px per screen px. `layers/layout.json` holds their screen places and those of the Yith
  (centre x, feet y, height) and of the messenger (left, top, height).
- For the game: `export.py` -> `export/` (all pictures cropped; `manifest.json`: sizes and feet anchor;
  `screen.json`: scenery in draw order with screen places, slots, furniture rules). Use these, not `trace/*/export`,
  whose anchor is about 65 px below the feet.
