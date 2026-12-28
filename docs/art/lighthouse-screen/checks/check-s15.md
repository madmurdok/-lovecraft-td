# BRU-165/S15 delta verify: messenger, ladder room, rift scale, export

K = this folder's working copy (nothing written inside K).
Scratch: scratch/bru165s15 (K copy in K/, views in v/, scripts run.sh, cmp.py, chk.py, d.py, tr.py, rects15.json).

## Verdict
Pass. Nothing blocks. The S13 should-fix findings 1-3 and the spec drift list are fixed. What is left is minor: wording in the spec, and placement data the game still has to take from final11.py.

## Measured (M)
- M, rerun: envoy.py, pieces.py, rift_art.py, final11.py, ladder_rooms.py, export.py in the copy (final11.py paths repointed). Every output is bit-identical to K (max diff 0):
  fixed/nodens_envoy.png, all 16 layers/*.png, layout.json, u_day/u_yith/u_other (1x and @2x), ladder_rooms.png, all 61 export/ files (manifest.json, layout.json and room_items.json identical as text). See cmp.py.
- M, pieces against s14/layers_before: boards, lock, plus, hut, hut_ripples, sky, sea, cliff, underground_a, underground_b and underground_stair are all unchanged (0 px differ). Only underground_ladder is new.
  The rift layers changed size on purpose: 3720x1440 -> rift 1541x995, ledge 1076x302, crack 414x736.
- M, messenger: fixed/nodens_envoy.png == trace/nodens_envoy/src.png (max diff 0). The figure against its source: 0.94 % of the silhouette differs (edge pixels only),
  0.19 % of the source's ink is lost, and the mean colour diff is 7.1. Both source and figure are a single connected piece, so there are no stray specks (alpha>20). paint.py is 109624 bytes, under 262144.
  The build.log still reports feet 65 px below the anchor (the known trace/*/export problem; the spec now points to export/ instead).
- M, screen: the messenger sits at screen 166,72 to 346.6,189 (117 px high). The smallest horizontal gap to the tower's opaque pixels is 47.6 px, at y 127.5 beside the lantern roof.
  He is 28 px below the 44 px top bar and far above the house roofs (y about 338).
- M, ladder room: sprite rectangles for all 11 ordinary rooms in each underground slot (u=[k,k,k], people on; rects15.json).
  In the ladder room every object stays at least 4.3 px inside the clear floor u+20..u+132, which is at least 7 px clear of the ladder rails (rails end at u+17.3).
  Objects stay at least 2.0 px below the vault, and the lowest bottom is 665.6 (feet on the floor band 664-669). In the plain rooms (now W=132), every object is at least 3.96 px inside 0..132. Nothing leaves a room.
- M, u_* against the old s14 pictures: changes above 24 levels occur only (a) in the crack/rift area and (b) in the ladder room (screen x 356-492, y 606-670).
  In u_yith, the small changed patches (rim spikes, the loose stones) come from re-rasterising at 7 px instead of 4. s14/u_other already held the new messenger, so the messenger has no "before" picture to compare.
- M, export: all 58 pictures are present. Every figure in export/ equals its trace figure.png cropped (diff 0). Manifest sizes equal the file sizes. Every figure's anchor y = picture height, and the lowest opaque row (alpha>=128) is within 3 px of the bottom.
  The screen uses: sky, sea, cliff, grotto, smugglers, both houses, hut and ripples, boards, lock, plus, the three rift layers, Yith, messenger, tower, tower_cut, three underground pieces, the 13 room pictures, the 18 items and 5 people. All are in export/.
  Not exported, correctly: wing_land/wing_sea (hut sources) and underground_stair (unused). The library glow and the room tints are code, not pictures.
- M, layout.json and room_items.json: final11.py reads both directly (lay(), LAY['yith'], LAY['nodens_envoy'], IT), and the export copies are identical, so they agree by construction.

## Judged by eye (E)
- E, messenger at full size (v/fist_src.png, v/fist_fig.png 4x; v/chest.png 2x): the spear is gripped. The shaft enters below the fingers and leaves above the knuckles on one line (also M: a single shaft stroke in envoy.py, with the fist drawn over it).
  Four fingers wrap the shaft and the claws hook under it. The arm runs into the back of the fist with a continuous outline. No pendant, and no left-over fingers of the old open hand.
  The sack has a patch, a drawstring tie, and a green crystal and a gold idol looking out. The shoulder cord ends in a rounded cap on top of the shoulder (reads as going over it; small).
  He faces and flies to the right, so he arrives from the left.
- E, on screen (v/env1x.png, u_other 1x): reads clearly at 117 px: spear, sack and collar all visible. Clear of the gallery, the roof and the top bar. Mid-air beside the lantern room, about 40 px out.
- E, ladder room (v/lad_day.png, v/lad_piece.png, mocks/ladder_rooms.png): a narrow ladder at the left wall from the vault to the floor. Nothing overlaps it in any of the 11 rooms.
  The hatch is weak: a dark trapezoid and a brown frame bar that merge with the dark vault rim. It reads as "the ladder goes up into the dark" rather than as a hatch. Acceptable.
  The room tint recolours the ladder too (orange-red in the ritual room, grey in blue-tinted rooms), the same as the old stair.
- E, rift (v/rift_pair.png, v/crack_pair.png): old and new look the same. Same place, the ledge tip meets the gallery deck, the Yith's skirt rests on the ledge top, nothing is cropped (rift top at y 42 sits under the top bar, as before). The crack is unchanged.

## Findings
### should fix (small)
1. **The spec says "all pictures cropped", but layers keep their canvas.** export.py crops only figures; layers are copied as they are.
   cliff.png is 1860x1292 with content only in rows 1067-1292 (83 % empty). hut_ripples is 703x763 with content in 185-663 x 702-759.
   underground_* and hut are nearly full. This is the same video-memory concern as S13 finding 2, but smaller. Either crop and record offsets, or correct the spec sentence ("figures cropped; layers keep their canvas").
   Files: kit-spec.md last bullet, export.py (SHIP loop).
2. **For a game with only export/, the screen places of the non-rift layers and buildings are missing.**
   layout.json has only the rift, Yith and messenger. These still live only in final11.py: sky/sea/cliff at 0,44-930,690, hut and ripples at (794-254*.265, 456), underground pieces at (u-12, 599) for u=362/202/42, both houses, the tower at x 432 with feet 589, the grotto at 532,590-772,692, the boat, room boxes and the tower floors.
   It is fine if the game task re-derives them, but the spec should say where they come from.

### minor
3. room_items.json boxes can be used with the cropped pictures, with small errors. They are in the coordinates of the source picture (size = fixed/<room>.png or trace/<room>/src.png, e.g. watch_gallery 861x658).
   The exported whole picture is the traced figure (856x654, up to 5 art px different), and the item PNGs are 0-2 px larger than their boxes. That is under 0.5 screen px at slot scale.
   A game can place items by box, scaled by slot_height/size[1], with lift = size[1]-box[3]. Not in the file, and so only in final11.py:
   draw order (list order; bunk/stove and bookcase/pedestal overlap), the pedestal glow point (346,50 in item px), people heights (keeper 55, dynamiter 44, harpooner 47, gunner 45 at a 50 px room), and the spacing rule (gap up to 15, 94 % of width, at least 1.5).
4. The spec's "clear width 110" for the ladder room: pieces.py says the clear floor is x 32-144 (112). final11 uses W=110 and centre u+76. The wide/tight rule names only "plain underground rooms" as wide, but the ladder room is also a wide slot in code (W=110, items spread).
5. "Art is painted at 3.5 art px per screen px" holds for buildings, pieces and rift layers. Room objects, people and visitors are scaled to fit (for example the messenger is 642 px for 117 screen px = 5.5, and the Yith 852/112 = 7.6). That is fine, but the game cannot assume 3.5 for figures.
6. Spec layer order puts "6. underground room shells" before houses and the tower. final11 draws them after the tower. No overlap, so no visible effect.
7. Rooms table: watch_gallery also has a map item (room_items.json) that the spec doesn't mention.
8. The hatch reads weakly (E above). The ladder takes the room tint.
9. S13 minor findings 5-14 were not rechecked (knowingly left).

## kit-spec.md against the files
- True: messenger description (mirrored, collar, trident in hand, patched sack, 117 px, left of the gallery); ladder and hatch replace the stair, and underground_stair.png is unused (still written by pieces.py, not shipped).
  Rift layers cropped at 3.5, with places in layout.json; Yith as cx/feet_y/h, messenger as left/top/h; final11.py is the current mock; export/ has sizes and the feet anchor.
  8 split rooms; rift as layer 8a; all State columns say done; underground 132x53.
- Wrong or missing: "all pictures cropped" (finding 1); "clear width 110" against 112 in the piece, and the ladder room missing from the wide-slot list (4); the 3.5 scale for figures (5); layer 6 order (6); the map item (7); where non-rift layer positions live (2).
