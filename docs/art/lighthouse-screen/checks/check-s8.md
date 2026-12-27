# BRU-165/S8 verify: day lighthouse screen art kit

K = this folder's working copy (nothing written inside K).
Scratch: scratch/bru165s8 (K copy in K/, combos in combo/, diffs in diff/).

## Verdict
Pass with fixes. The kit is complete for the screen and fully reproducible. No defect blocks
accepting the look. What needs doing before or during the move into the game: the gaps in the
export format (props not split out, every sprite's anchor 65 px off) and a handful of
trace defects (shrine, Yith trumpet count, dynamiter cap, the big house's right wall, the gun-yard chain).

## What was measured
- paint.py sizes: all 27 under 262144 bytes. Largest: smugglers 256205 (5.9 KB headroom), yith 249723, harpooner 240757.
- Paint program -> figure: each trace/<part>/paint.py re-exported in the copy (brushwork export, then trace_game.py):
  all 27 figure.png files came out **bit-identical** to K's (maxdiff 0). Log: rerender.txt.
- final8.py in the copy (paths rewritten): day4, full_a, full_b, plain and @2x, all **bit-identical** to K's.
- backdrop.py and pieces.py in the copy: all 11 layers/*.png **bit-identical**.
- Figure vs source (bounding boxes aligned, source resized to the figure's box), diff.py, images in diff/:
  alpha mismatch 0.2-1.9 %, mean RGB difference 5.7-23.2. Outliers: shrine (ink lost 5.8 %, mean 23.2)
  and yith (ink lost 5.2 %, mean 22.1). Every other part has under 2.1 % ink lost.
  ("ink lost" = source pixels darker than 45 that came out lighter than 90 in the figure)
- Yith tentacles: green runs counted on 9 scanlines in the figure: 8 tentacles (one splits into 2 runs at a highlight).

## Findings

### should fix
1. **Room art is not split into main / props / person** (kit-spec "Room = layers"). Each room figure is one
   picture holding the main object and the props together (lamp_shed: lens + lantern shelf + cans; observatory:
   orrery + globe; watch_gallery: binoculars + flags + map table; shooting_range: target + rifle rack).
   The rule "props only in slots at least 106 px wide" cannot be applied, and there is no assets/rooms/<id>/ export.
   People are separate (keeper_man, ritual_man, dynamiter, harpooner, gunner). Needs a decision: split, or drop the rule.
   Files: trace/<room>/figure.png.
2. **Every sprite's anchor is wrong**: every build.log says "WARNING feet 64-65 below the anchor line ... it would
   sink into the ground" and "margin crossed" (all 27 parts). The mocks crop to the bounding box, which hides this. The game's
   sprite.json/game.png would stand each figure 65 art px too low. Files: trace/*/build.log, trace/*/sprite.json.
3. **Yith has 5 red trumpets, not 4** (owner: four). Counted by eye at 3x in fixed/yith.png and figure.png:
   a large bell at top right, two round mouths in the middle, a round mouth on the left, a bell at bottom left.
   In the figure the left mouth's dark inside is mostly lost, so it reads as 4-5. Eyes 3, stalks 4 with flower tips,
   tentacles 8, two claws, globe head yellowish, ridged cone: all hold. File: trace/yith/figure.png (zoom in z1 crops).
4. **Shrine trace lost ink**: the outer ink line on the arch's left side, most crack lines on the stone and the darker
   ink of the beard and drapery are gone. The stone reads as flat cream blocks. Measured ink lost 5.8 %, the worst of the kit.
   File: trace/shrine/figure.png vs fixed/shrine.png (diff/shrine.png).
5. **Big house right wall lost its brick pattern**: the teal brick column on the right became flat near-black
   (zoomed 1:1). The left wall keeps its pattern, so the house is lopsided. File: trace/house_big/figure.png, right edge x~1050-1198 of the box.
6. **Dynamiter cap changed colour**: grey-green flat cap -> blotchy brown with dark patches, and a black patch on the left
   thigh. File: trace/dynamiter/figure.png (diff/dynamiter.png).
7. **Gun-yard chain hangs from nothing**: the chain is cut by the top edge of the source, so in the hut it ends in mid-air
   above the gun (full_b@2x around x 1640-1660, y 1020). File: fixed/gun_yard.png, trace/gun_yard/figure.png.
8. **Underground room with the stair: furniture stands on the stair.** Objects are centred at u+84 with up to
   96 px of width, so the altar, bunk, barrels, flags and target all cover the lower steps (every combination in combo/m_under.png,
   and full_a/day4 with the ritual room). The tower avoids this by aligning objects to the right. File: mocks/final8.py `furnish(...,u+66+18,...)`.
9. **Pieces still drawn by mock code, not by paint programs** (kit-spec said "paint program to write"):
   the underground rooms, boards, padlock, "+" and the hut's piles and gangway come from pieces.py (PIL drawing);
   sky, sea and cliff come from mocks/backdrop.py. Both are reproducible and editable as Python, but they are not
   brushwork paint programs. Effects the game must re-create because only mock code makes them: tower floors tinted per room,
   the closed and cut tower composited floor by floor, the library's green glow (an ellipse painted by final8), and the Yith's oval window.
   The night gaunt is ref/night_gaunt.png (reused, as planned).

### minor
10. Labels sit 4 px under the floor line and cover the lowest few px of objects (bases of the shrine, sigil stone, crate,
    bunk legs) in every slot type (c2 tower crop, combo montages).
11. Ritual altar: the front-panel ornament and the gold edge lines merged into flat black (diff, m_rest.png).
12. Shadows painted into figures: lamp_shed, observatory, powder_store, tillinghast_lab, sigil_room have the source's
    ground shadow traced as part of the figure. That makes the bounding box wider and leaves dark wedges on the slot floor.
13. Lamp_shed lens highlight became pale flat blobs; tillinghast_lab lost its small orange indicator light; sigil_room lost its soft glow;
    gunner has a stray red speck on the right boot.
14. The locked lean-to attic shows only a padlock, no boards (all other locked slots have boards) (day4).
15. In the water hut the boat's bow touches the hut's left door post (combo/m_hut.png, boathouse frames).
16. Big house: objects fill only ~40-60 % of the 142 px rooms; watch_gallery and tillinghast_lab look small there (judged by eye).
17. trace/wing_land is not used by final8 (the lean-to is house_lean); either a leftover or meant for later.
18. final8.py imports mock2/mock, which on import write A.png, B.png, V.png, G1.png, G2.png and G-map.png into the cwd and
    read /Users/.../lovecraft-td/LT-261/shots/all.png (outside K). The dependency on files outside K is a risk for reproducing.
19. sigil_room shows a plain five-pointed star; kit-spec says Elder Sign (owner accepted the look; noted only).

## Owner decisions checked (by eye at full size or zoomed)
- Tunnels: none present. Sea rooms only in the hut: true in all 3 screens (and the code only puts w[7] in the hut).
- Big house: no inner stairs; rooms 26-168 / 174-316 = 142 px each (final8 code), visually matches the figure's posts.
- Watch gallery: binoculars on a tripod (not a telescope). Target: concentric rings (3 red, 3 white + bull). Dynamite: short, thick.
- Smugglers: one oar, held by the old man; no loose oars visible. Gunner: flat cap, scarf, work jacket, holds one shell.
- Yith: see finding 3 (trumpets 5); the rest holds.

## Combinations tried (combo/combo00-10@2x.png, montages m_tower/m_big/m_lean/m_under/m_hut.png)
11 screens rotate the 11 ordinary rooms so that every room sits once in every slot (6 tower floors, 4 big house,
2 lean-to, attic, 3 underground). The hut alternates between boathouse and gun_yard. Nothing broke: no object leaves its room,
the tall ones (observatory, shrine, sigil, cultist) clear the ceilings in tower floor 6 and in the attic. The only systematic problem is finding 8.
