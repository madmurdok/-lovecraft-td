# BRU-165/S13 delta verify: lighthouse screen kit after the first check

K = this folder's working copy (nothing written inside K).
Scratch: scratch/bru165s13 (K copy in K/, my renders in K/mocks/mine/, views in v/, diffs in diff/ and diffold/).

## Verdict
Pass with fixes. Nothing blocks. All six claimed fixes hold (one only in part: the stair). Rift, crack and the split items are clean
enough at screen size. The one systematic problem left is furniture over the stair in the underground room that has one.

## What was measured (M) and judged by eye (E)
- M: reran split_props.py, rift_art.py, final10.py, combos.py in the copy: all 18 fixed/<room>__<item>.png, 3 rift layers,
  t_day/t_yith/t_other and combo_0..3 (plain and @2x) are bit-identical to K (max diff 0); room_items.json identical. (cmp.txt)
- M: every trace/<item>/src.png equals its fixed/<room>__<item>.png (max diff <=2), so the traces are of the current split.
- M: paint.py sizes, all 45 under 262144. Least headroom: library__bookcase 257936 (4.2 KB), smugglers 256205, yith 247662.
- M: figure vs source (the first check's diff.py, diff.txt). Ink lost: shrine 5.80 -> 3.47 %, yith 5.17 -> 4.44 %.
  Split items: all <= 3.0 % except lamp_shed__lens 5.64 % (glass highlight flattened, as in the whole lamp_shed before).
- M: the Yith's red head: 4 openings (top-right bell, centre round mouth, left mouth, bottom-left bell); confirmed by eye at 5x (v/yith_red.png).
- M: house_lean old vs new figure: 177 pixels changed, all in the right wall strip; the brick lines are slightly clearer (v/lean_strip.png). Not worse.
- M: house_big: 65332 pixels changed; the right wall now shows its brick column like the source and the left wall (v/big_right.png).
- E: dynamiter cap grey-green, trousers grey, no black patch (v/dyn.png). E: gun-yard chain reaches the hut's ceiling beam in t_other@2x (v/hut.png).
- E: shrine regained the arch's outer ink line and the crack lines on arch and steps (v/shrine_d.png vs v/shrine_old.png).
- M: my own renders, mocks/mycombos.py: 11 screens rotate all 11 ordinary rooms so each sits once in every slot (6 tower floors,
  4 big house, 2 lean-to, attic, 3 underground), hut alternates boathouse/gun_yard, buyers off; one more screen with all three buyers.
  Every sprite rectangle placed by furnish() is logged (mine/rects.json) and checked against the slot box (rects.py):
  nothing leaves its room except the keeper in the attic (1.6 px past each side of the 74 px box) and the gun yard 2 px above
  a 64 px hut box (the chain meets the beam; intended). Montages v/m_*.png checked by eye.
- M: rift layers: rift.png 1 component; rift_ledge.png 1 + 3 small ones (the loose stones under the tip, drawn on purpose);
  rift_crack.png 1. The top of the rift (glow only) reaches screen y 41.75, under the 44 px top bar; the rim spikes stop at y 47, nothing is cut.

## Findings

### should fix
1. **Furniture still covers the stair in the underground room with the stair.** Objects are now right-aligned (u+127), which clears the
   lower steps, but the stair rises across about two-thirds of the room, so most rooms cover its upper half: the keeper's bunk has the
   stair running through it, the lamp lens, kegs, orrery, bookcase, gallery flags, target, sigil stone and shrine cover the upper steps,
   the cultist's hand and the resonator's globe cover the top step. Visible at 1x. Files: mocks/final10.py (underground loop, `furnish(c,k,u+127,...,'r',0)`),
   layers/underground_stair.png. Evidence: v/m_und_a.png, v/m_und_b.png (right column), v/stair6.png, v/stair.png.
   Needs a decision: a narrower/steeper stair, a cap on object width in this slot, or accept it.
2. **Rift layers use a different scale and a full-screen canvas.** rift.png, rift_ledge.png and rift_crack.png are 3720x1440 each (4 px per screen px,
   covering screen 0,0-930,360). Their content only fills 1756x1139, 1224x339 and 474x843. Other kit art is 3.5 px per screen px (kit-spec),
   the backdrop is 2 px per screen px. In Godot that means three 5.4 Mpx textures, about 21 MB of video memory each uncompressed, which matters for the web export.
   They also cannot be placed by the same rule as the other layers. Fix: crop to content, record the offset, and paint at 3.5. File: mocks/rift_art.py `Z=4`, `W=930,H=360`.
3. **Carried over from the first check, still open: every sprite's anchor is 64-65 px off.** All 45 build.log files, the 18 new item traces included,
   say "feet 65 below the anchor line". Files: trace/*/build.log, sprite.json.

### minor
4. Underground stair slot never uses the wide row (W=0), and the plain underground rooms get W=128 while kit-spec says 132. final10.py underground loop.
5. Lamp lens lower rim (mirrored completion): a 5 px step in the outer edge on the left where the mirrored part meets the original (item y~383),
   a vertical seam at item x~103, and on the right a ~40 px stretch of rim cut straight with no ink outline (item x~360, y 400-440). A piece of the
   can's cable lies across the base. Visible zoomed, at most about 1 px at @2x. fixed/lamp_shed__lens.png, trace/lamp_shed__lens/figure.png (v/lens_bot.png, v/lens_sides.png).
6. Bunk right end (pasted copy): a vertical seam at item x~345 where the mattress outline breaks, with the blanket's dark tuft repeated.
   About 1 px on screen. fixed/keeper__bunk.png (v/bunk_r.png).
7. Third keg (mirrored halves): the lid is cut flat along a straight line, the left keg's right side is cut straight with a black block at its foot, and there is a sliver behind the top keg's right side.
   Not visible at @2x on screen (v/kegs.png vs v/kegs_scr.png). fixed/powder_store__kegs.png.
8. Items lifted above the floor in wide slots, because they keep their height in the whole picture: kegs 4.0 px, gallery flags 3.1, bookcase 2.7, map 1.9 (rects.py "lift").
   On the house floors this reads as standing further back, not as floating (v/wide_zoom.png). Judged acceptable.
9. Cables end in straight cuts: the lab box's cable at its top-left and bottom-right, and the resonator's side cable stubs and right housing. About 1-3 px on screen.
   fixed/tillinghast_lab__box.png, __resonator.png (v/items_4.png).
10. Grimoire pages under the green glow became flat green blotches in the figure (lettering gone). The mock's glow covers it on screen. trace/library__pedestal/figure.png (v/items_2.png).
11. Shrine is better but still the highest ink loss of the whole-room figures (3.47 %): the inner arch rim on the left is thin, and the steps have fewer cracks than the source. diff/shrine.png.
12. rift_ledge.png has no soft edge (0 semi-transparent pixels). It is fine when scaled down; at 1:1 it would show jagged edges.
13. Loose stones under the ledge tip hang in open sky outside the tear, next to the tower (rift_art.py "loose stones"). Intended by the code; they read as debris.
14. Carried over: the boat's bow touches the hut's left door post (v/m_hut_a.png); labels cover the bottom few px of objects; the locked attic shows a padlock with no boards (t_day).

## Rift, crack, buyers (E unless noted)
- Ledge meets the gallery deck: the tip starts at deck level just right of the deck's bracket, about 1 screen px above it, and passes behind the tower (v/ledge.png).
- The Yith's fur skirt rests on the ledge's top line (feet at y 186, ledge top about 183.5 at x 640, the lit edge 2.4 px below it): it stands on the rock, not floating.
- Order: sky, houses, hut, then rift and ledge, then tower. The tower is in front of the rift; the rift (bottom at y 326) does not reach the houses (tops at about 338-340) (M from code and bbox).
- Buyer states match the spec: t_day has an empty grotto, the crack and an empty sky, with no panel row lit. t_yith has the open rift with the Yith. t_other has the boat in the grotto, the night gaunt left of the tower,
  the crack still shown, and two panel rows lit (v/two.png, v/rift_y.png, v/rift_d.png).
- Split items checked at full size: no crumbs (connected components: 1 per item; the shelf figure has one 16 px speck, the pedestal source two of 1-2 px). The bookcase bottom and the bunk's right end
  are completed, and the map, flags, binoculars, globe, orrery, target, rack and crate are clean (v/items_0..5.png).

## kit-spec.md against the files
- "art is painted at 3.5 art px per screen px": the rift layers are at 4 and sky/sea/cliff at 2 (finding 2).
- "Screen layers, back to front" has no entry for the rift or ledge; only the last section places them ("behind the tower, after the houses").
- The "Room = layers" section still describes props.png "drawn only in slots at least 106 px wide". It is superseded by the split items and the wide/tight rule; the hut is 106 wide but is not a wide slot.
- The tables are out of date: "State" still says "to draw" for rooms, people, the boat and the Yith (all are drawn). Reference pictures are final3/final4; the current ones are t_day/t_yith/t_other.
  watch_gallery's main object is a "brass telescope" in the spec, but binoculars in the art and in room_items.json. The sigil is an "Elder Sign" in the spec, a five-pointed star in the art.
- The spec says "The Yith stands on a rock ledge ... layers/rift.png, rift_ledge.png". The Yith is not in those layers: its place (centre x 640, feet y 186, height 112) exists only in final10.py. The game needs it written down.
- True as stated: 8 split rooms; tight-slot fallback (attic: powder_store, lamp_shed and keeper show the main item only); sigil, shrine and ritual whole; boathouse and gun yard whole and only in the hut;
  buyers only when picked, any number; the night gaunt left of the tower; final10.py is the current mock; tower floor boxes 98 to 81 (98-3.4*i in code).
