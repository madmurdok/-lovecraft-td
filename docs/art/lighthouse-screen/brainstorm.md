# BRU-165: day lighthouse screen, composition brainstorm (2026-12-27)

Brief: the args of run wf_c5c71ed6-e65 (key points: whole lighthouse in cut-away on opening, spiral stairs, 13 rooms fit any floor or wing, a place for three buyers).

Stats: {'baseline': 15, 'ideas': 110, 'clusters': 75}; canary: {'id': 'C76', 'bucket': 'radical', 'survived': True, 'feasibility': 3, 'novelty': 4}

## Baseline

- Classic straight side cut-away (Fallout Shelter style): tower centred, stacked floor slices joined by a zigzag spiral stair, wings on a ground line with land left and sea right, buyers as three doors or icons at the edges.
- Dollhouse cut: the front half of the tower wall is removed, showing curved back walls, ellipse floor slabs and a central spiral stair, with outbuildings opened the same way.
- Modular props kit: each room is 3-6 separate furniture sprites plus a tinted wall and floor tile, arranged by code by anchor rules (left, centre, right, hanging) to fit any width.
- Three-slice room art: each room has a fixed hero object in the centre, stretchable or repeatable wall segments and end caps, clipped to the tapering floor shape.
- Uniform room cell: paint each of the 13 rooms once at one fixed size that fits the narrowest floor, and fill the leftover width with stairs, masonry, barrels and windows.
- Paint each room wide with the key content in a central safe area, then crop or mask it per space (13 pictures, one for every floor and wing).
- Per-room, per-size paintings: three widths (wide, medium, narrow) for each of the 13 rooms, about 39 pictures, each space mapped to one size.
- Isometric or three-quarter cutaway with the tower on a rock, rooms as wedge-shaped floors and annexes clustered around at different depths.
- Buyers have fixed physical spots: a smugglers' boat at a sea jetty, a shimmering time window in a wall for the Yith, a sea horn on the rocks for Nodens' servants, each lighting up or animating when available.
- Empty spaces show bare stone with a plus sign or dust and crates, locked ones are boarded up, dark or under scaffolding with a padlock and the required upgrade, and built ones are lit and furnished.
- Spiral stair as a continuous separate column along one side or the centre of the tower, built from one repeatable per-floor segment, with rooms filling the rest of each floor.
- Full-screen illustration with side panels removed: clicking a free space or room opens a contextual popup with the build list, people and upgrades.
- Tower cross-section carried down into the rock, with a cellar or sea cave holding the boat dock and the buyers' meeting place, giving extra room below ground.
- Outbuildings as cut-away gabled sheds in two tiers, on stepped rock ledges to the left and on piers or stilts over water to the right.
- Zoom on click: the overview shows room silhouettes with a distinctive colour and large emblem prop, and clicking one zooms in to a detailed view.

## safe (11)

### C18 Code-drawn shell plus per-room furniture cluster (F 5, N 2)
Code draws each space's shell (curved tapered walls, beams, stair cut-out, window) from polygons; each room is a generated furniture cluster in two widths (26) plus wall tint and floor material.

- cheapest_experiment: Code shell in the flat cel palette plus two generated clusters in floor and wing.
- kill_criterion: The code shell looks clearly cheaper than the painted furniture and cannot be fixed by line and tone settings.
### C20 Fixed-size room cell plus filler (F 5, N 2)
Each room painted once as a fixed-size bay or vignette (fitting the narrowest space, possibly framed in a stone arch); leftover width or height is filled by code-drawn stairs, masonry, barrels, shelves and windows.

- cheapest_experiment: Place one cell in top floor, ground floor and wing with filler.
- kill_criterion: On the widest space filler takes more area than the room and it looks empty.
### C51 Tiered sheds, ledges and piers (F 4.7, N 2)
Outbuildings as cut-away sheds or houses and grottoes on stepped rock ledges to the left and piers, pile decks, cliff shelves or grottoes over water to the right at several heights; optionally same cell size as floors, sea drawn by code as a translucent animated band.

- cheapest_experiment: Mock two tiers a side with floor-sized cells.
- kill_criterion: Four cells a side do not fit at floor size.
### C1 Straight centred side cut-away (baseline) (F 5, N 1)
Fallout Shelter style: tower centred, stacked floor slices joined by a zigzag spiral stair, wings on a ground line with land left and sea right, buyers as three doors or icons at the edges.

- patches: ['Draw the tower wider than on the board, cap levels at 6, use one near-common cell proportion for floors and wings, cut the wings open, and give the stair its own column.', 'Use it only as the frame: fewer, taller cells, opened annexes and an any-space room kit (C16, C18 or C20).', 'Keep the flat side view but make rows about 80 px tall by using full height, open the wings with the same cell format as floors, add a real spiral stair column, and use C16 or C20 room assembly and C61 buyer spots.']
- cheapest_experiment: Grey-box HTML or Godot mock at 1280x720 with 6 levels, 4+4 wings and any three generated interiors dropped in.
- kill_criterion: At 6 levels the rooms are still thin strips (under about 70 px high) and furniture cannot be recognised.
### C16 Code-placed modular prop kit (F 4, N 2)
Each room is a set of separate object sprites (hero, secondary, wall item) plus wall tint and floor tile; code packs them by anchor slots and priority to fill any width, dropping low-priority items in narrow spaces.

- cheapest_experiment: Three rooms with 4 props each, packed by script into narrow floor, wide floor and wing.
- kill_criterion: Packed rooms look like scattered stickers beside a single painting, or tuning the rules exceeds painting variants.
### C35 Material-based state language (F 5, N 1)
Built spaces warm and furnished, free ones bare stone or scaffolding with chalk outline, plus sign or crates, locked ones boarded, tarped or under scaffold with padlock and required upgrade.

- cheapest_experiment: Mixed-state mock shown for 3 seconds to two people.
- kill_criterion: State is misread on more than one space in six.
### C43 Spiral stair as repeatable separate column (F 5, N 1)
Continuous stair column along one side or centre built from one repeatable per-floor segment; rooms fill the rest.

- cheapest_experiment: Draw a helical stair column in Godot for 4 and 6 levels.
- kill_criterion: It consumes over a quarter of floor width or does not read as spiral.
### C48 Cellar or sea cave below the tower (baseline) (F 4, N 2)
Cross-section carried down into the rock with a cellar or sea cave holding the boat dock and buyers' meeting place.

- cheapest_experiment: Mock with 6 levels and a 110 px cave.
- kill_criterion: Floor rows fall below about 60 px or buyers are not noticed.
### C68 Full-screen art with contextual popups (F 4.3, N 1.7)
Side panels removed; clicking a space or room opens a popup with build list, people and upgrades.

- cheapest_experiment: Clickable grey-box with one popup and the existing list inside it.
- kill_criterion: Common tasks need noticeably more clicks than today.
### C23 Wide painting with safe area, cropped or masked (F 4.7, N 1)
Paint each room wide with key content in a central safe area, then crop or mask per space.

- patches: ['Put hero content in a square safe area, choose the crop offset per space and end crops behind a torn or arched mask.']
- cheapest_experiment: Crop three wide paintings to the top, ground and wing shapes.
- kill_criterion: Crops cut key objects or height differences force visible rescaling.
### C27 Three width variants per room (F 4, N 1)
Three widths (wide, medium, narrow) painted for each of 13 rooms, about 39 pictures, each space mapped to one size.

- cheapest_experiment: Produce three widths of two rooms from an approved reference and time the owner's review.
- kill_criterion: Variants do not look like the same room, or approval takes more than a few minutes per room.

## adjacent (37)

### C34 Generic construction stage, art swapped in later (F 5, N 3)
A newly built room shows a shared scaffolding-and-workers stage and becomes its real painting next dawn, so art ships room by room.

- patches: ["Add the room's hero prop, crated or half-assembled, to the scaffold from the first moment.", "Add the room's hero object under a tarp or crate within the scaffolding from the first moment, then the finished room at dawn."]
- cheapest_experiment: One scaffolding card on two spaces with emblems.
- kill_criterion: Players think a working room is not finished.
### C61 Fixed physical spot or summon device per buyer (F 5, N 3)
Each buyer has its own station with a summon object: lantern signal bringing the smugglers' boat to a jetty, a time window (wall, stair frame, standing stones or cellar crystal) for the Yith, a sea horn over rocks, pool or whirlpool for Nodens' servants; lit or animated when available, possibly in a sea cave reached by the stair.

- cheapest_experiment: Mock three stations in dormant and lit state with full wings.
- kill_criterion: Stations are confused with buildable rooms or do not fit in the full case.
### C74 Upgrades live on clickable lantern and oil tank (F 5, N 3)
Upgrade panel deleted: click the lens to upgrade beams, a tank with visible fuel level for oil; a beam level visibly unlocks the floor below the lantern.

- cheapest_experiment: Mock with lantern tag and tank, ask how to upgrade the beam.
- kill_criterion: The upgrade is not found without a hint.
### C5 Shadow interiors: silhouettes and light (F 4.7, N 3)
Interiors are near-black silhouette masses against light (daylight back wall or window pool) with only a few rim-lit or coloured props; darkness and silhouettes tolerate scaling and cropping, so about 13 sets cover every space.

- patches: ['Always use a pale daylight back wall and one coloured hero prop per room.']
- cheapest_experiment: Turn 13 generated props into flat black silhouettes on pale panels at 200x80 px and ask someone to name each room.
- kill_criterion: Fewer than 9 of 13 rooms recognised, or the scene is read as night.
### C33 Code-animated moving part as identity and state (F 4.7, N 3)
Each room gets one small loose part animated by code; only built rooms move, so state reads by motion.

- patches: ['Treat it as a layer over a room kit, with state also shown in the still picture.']
- cheapest_experiment: Animate three parts (pendulum, lens, resonator spark) in the mock.
- kill_criterion: With six moving parts the screen is distracting or motion adds nothing to recognition.
### C37 Tower physically rises when upgraded (F 4, N 3.7)
Lantern cap is a separate card; missing levels are a ghost outline in the sky; buying a beam upgrade jacks the cap up and slides in a masonry ring.

- patches: ['Make the ghost levels clickable cells and reserve the full height from the start.']
- cheapest_experiment: Tween the cap up and slide one ring in at 4, 5 and 6 levels.
- kill_criterion: The owner rejects a height different from the board, or the 6-level tower does not fit the frame.
### C55 Diegetic signboards and flags, names on demand (F 4.7, N 3)
Blank signboards hang on stair rail or gables, names written only on hover or reveal-all; status shown by a flag per window (raised, furled, missing).

- patches: ['Use flags as a secondary cue to material states (C35) and keep a reveal-all key.']
- cheapest_experiment: Mock with flags in three states, names off.
- kill_criterion: Flags are not understood without explanation.
### C32 Reuse board unit sprites as inhabitants (F 4.3, N 3.3)
Already painted tower and unit sprites are placed inside the cut as room people; only rooms without a board counterpart need new art, and the screen teaches the night board.

- patches: ['Compose base and aim layers, crop the pedestal, use them as hero props, and make new art for Shooting range, Shrine and Watch gallery.', 'Use board sprites as supporting figures and give each room its own hero prop.']
- cheapest_experiment: Drop the ten existing cards into the current mock at floor scale; no new art.
- kill_criterion: The cards' viewing angle or pedestal looks wrong indoors for most of them.
### C65 Side loupe or porthole inset (F 4.3, N 3.3)
Whole cutaway stays on screen with small emblem rooms; hovered or clicked space is shown large in a round brass loupe beside the tower (same pieces doubled or a separate lens painting plus tiny emblem).

- cheapest_experiment: Add a loupe over the mock showing the selected room doubled.
- kill_criterion: The loupe covers wings or players ignore it.
### C73 Diegetic harbour objects replace the side panel (F 3.7, N 3.7)
Chalk tide board counts free people, quay ledger lists buildable rooms, beam upgrades bought by clicking the lantern.

- patches: ['Add a game-drawn title and hover outline on each object.', 'The board always shows live numbers, the ledger opens a normal list, and each object highlights on hover.']
- cheapest_experiment: Place a chalk board and ledger in the mock and ask where to build.
- kill_criterion: New players do not find the build list within about 5 seconds.
### C21 Borderless ragged-edge vignettes (F 4.3, N 3)
Freeform vignette with ragged ink edges on white, shell shows between vignette and walls, placed left, centre or right at one of three scales; 13 vignettes plus 2 shells.

- cheapest_experiment: Generate and trace 3 vignettes, place each on two shells at three scales.
- kill_criterion: Halos or cut-out edges are visible, or line weights clash between neighbouring rooms.
### C25 Heart and overflow picture pair (F 4.3, N 3)
A square heart picture fits the narrowest floor and an overflow picture continues the story on wide floors and wings, with an arch hiding the join; 26 pictures.

- cheapest_experiment: Two rooms with heart and overflow at narrow, medium and wide widths.
- kill_criterion: The two halves read as two different rooms.
### C70 Blueprint drawer strip (F 4.3, N 3)
Slim bottom strip as the keeper's table; 13 blueprint cards fan up only while a free space is selected, with a ghost preview of the room.

- cheapest_experiment: Mock 13 cards of 90 px with name and price at 1280x720.
- kill_criterion: Text on cards is below 12 px or the strip hides ground wings.
### C6 Ragged off-centre breach cut (F 4.3, N 2.7)
A jagged vertical breach down the seaward third leaves the outer wall intact on the left; ragged masonry lips drawn as overlays hide every room edge over oversize room pictures.

- cheapest_experiment: Mask three oversize room pictures with a jagged polygon in one mock.
- kill_criterion: The remaining opening is narrower than about 180 px at the top floor or reads as storm damage rather than a cut-away.
### C26 Diorama seen through shaped openings with parallax (F 3.7, N 3.3)
Each room is a large square diorama behind the cut; openings of different shapes reveal it, parallax on mouse move slides hidden parts into view; 13 pictures.

- patches: ['Keep all identity in the area visible at rest and split dioramas into 2 layers with only a few pixels of drift.', 'Centre the hero object so it shows in every opening, and use parallax only as decoration.']
- cheapest_experiment: One diorama behind three opening shapes with mouse drift in Godot.
- kill_criterion: The room is not recognised with the mouse still.
### C31 People are the recognisable unit (F 4, N 3)
Each room is recognised by one or more posed figures with a signature tool (harpooner, gunner, scholar) at constant human scale in every space over a plain or shared shell with a few props; optional two-frame idle.

- patches: ['Leave the signature tool in the room when it is unmanned.']
- cheapest_experiment: Generate 6 figures with tools and view them at 60-70 px height.
- kill_criterion: Figures are not told apart at that height without tools or labels.
### C36 Locked spaces as not-yet-built future (F 4, N 3)
Locked top levels are bare scaffolding open to sky; unopened wings are pegged foundations and boarded cave mouths that fill in when unlocked.

- patches: ['Carry the lantern and the spiral stair on the scaffold frame.', 'The lantern stands on top of the scaffold frame from the start, with the stair visible through it.']
- cheapest_experiment: Mock with 4 stone levels plus 2 scaffolded levels and the lantern on top.
- kill_criterion: It looks like a ruin or the lantern seems unsupported.
### C38 Elastic floor heights by state (F 3.3, N 3.7)
Locked floors compress to thin bands, free ones medium, built taller, hovered or selected one swells (fisheye) while others shrink; one painting per room scaled and masked.

- patches: ['Fix heights by state and let hover add only a small swell without moving neighbours far.']
- cheapest_experiment: Interactive grey-box in Godot with six rows and click-to-swell.
- kill_criterion: Mis-clicks occur or the tower outline breaks at extreme combinations.
### C52 Lean-tos welded to the tower wall (F 4, N 3)
Outbuildings are cut-open lean-tos climbing the outer wall at half-floor heights, land left and sea right, entered from stair landings, same opening shape as floors.

- patches: ['Cap at two per side on the lower half, with the rest on the ground.']
- cheapest_experiment: Mock with 0, 4 and 8 lean-tos.
- kill_criterion: With 8 built the lighthouse outline is lost.
### C57 Buyers walk or land in and queue on stairs or door (F 4, N 3)
The day's buyer physically arrives by its own route (boat, glass silhouette, gargoyle-like landing, climbing the stair) and waits as a clickable figure on a landing, gallery or door queue; player hands over a relic there; known buyers may be called by a bell rope.

- cheapest_experiment: Place three figure placeholders at their spots in the mock and test finding them.
- kill_criterion: Buyers are not found in 3 seconds or block room clicks.
### C66 Establishing shot then push-in bands (F 4, N 3)
Opens on the whole cutaway, then glides to one of three framings of the same double-size art; code fades small details in overview.

- patches: ['Glide only on scroll or click, never automatically, and keep a one-key return to the whole view.']
- cheapest_experiment: Tween a camera over the 2x mock between four framings.
- kill_criterion: Players keep returning to the full view for ordinary building.
### C42 Half-floor split alcoves around central stair (F 3, N 3.7)
Central stair spine; each level is a pair of half-height-offset alcoves, one for the room and one for crew and stores, making spaces near-square.

- patches: ['Widen the tower on this screen and make the room alcove clearly larger than the crew alcove.', 'Give the room the larger alcove and use a thin crew alcove, merged on the top floors.', 'Alternate: each room takes one large alcove and the crew nook is small, with sides swapping by level.']
- cheapest_experiment: Rectangle mock at 6 levels with real pixel sizes.
- kill_criterion: The room alcove is under about 110x80 px at the top.
### C45 Tower pushed right, staggered theatre flats (F 3.7, N 3)
Tower at about 65 percent width on sea cliff; land annexes in three staggered flats on the left, sea annexes on piles; buyers enter from their own stage wings (jetty, stair window, tide grate).

- patches: ['Move the panels away (C68 to C70) or stack the sea annexes vertically on piles.']
- cheapest_experiment: Full-width rectangle mock with 4+4 wings.
- kill_criterion: Sea wings and buyer places do not fit on the right.
### C41 Off-centre splash view with heights growing upward (F 3.3, N 3.3)
Tower at left third seen slightly from below, floor heights grow toward the top to offset narrowing width so areas are equal; sea on right carries wings, buyers and menus.

- patches: ['Keep the growth small, use a constant hero size, and stack land wings on two tiers.', 'Stack the land annexes on ledges, or move the tower to about 40 percent.', 'Set the tower at about 38 to 40 percent and stack land annexes in terraces on the left.']
- cheapest_experiment: Rectangle layout for 6 levels with 4 land wings left of the tower.
- kill_criterion: Land wings do not fit, or top rooms look wrong when cropped to portrait.
### C49 Iceberg frame (F 2.7, N 3.7)
Horizon at mid-frame: top half daylight tower and wings, bottom half rock and sea section with caves for annex overflow, buyers and locked foundations.

- patches: ['Put the horizon at roughly two thirds down and move the panels off the picture.', 'Lower the horizon so rock takes about a quarter to a third of the frame.', 'Put the horizon at about 65 to 70 percent down, with the underwater part mostly at the sides and below.']
- cheapest_experiment: Rectangle mock with the horizon at 50 and 68 percent for 6 levels.
- kill_criterion: At 68 percent the rows are still below about 60 px.
### C69 Radial build fan at the spot (F 3.7, N 2.7)
No build list: clicking a free space opens a radial fan of room miniatures that fit; full width goes to the illustration.

- patches: ['Show at most 6-8 miniatures with details on hover, use a half fan near edges, and keep unavailable rooms in a second page.', 'Show only rooms that fit and are affordable first, in a half ring turned toward the centre.', 'Show only rooms that fit, in up to two arcs, with cost and description for the hovered one; clamp at screen edges.']
- cheapest_experiment: Mock the fan at a top floor and an edge wing with 12 rooms.
- kill_criterion: Cards overlap or leave the screen, or prices are unreadable.
### C2 Front wall removed or hinged: dollhouse floors (F 4, N 2.3)
The front half of the tower wall is removed or swung open, showing curved back walls, ellipse floor slabs as wide stages with prop cards at depth positions, and a central spiral stair; outbuildings opened the same way.

- cheapest_experiment: Code-drawn shell with 5 ellipse floors and 6 white-background prop cards placed on them, one screenshot.
- kill_criterion: Side-view props look like they float or slide on the elliptical floor, or usable height per floor falls under 60 px.
### C28 Generate every room-shape combination, approve by exception (F 3, N 3.3)
Script generates every room in every space shape from a code-made mask and an approved reference, several seeds, automatic check picks best; owner reviews one contact sheet per room.

- cheapest_experiment: Run two rooms by five shapes by four seeds and compare the automatic pick with the owner's pick.
- kill_criterion: The owner overrides the automatic pick in more than about a third of cells.
### C54 Notes as leader-line annotations in the sky (F 4, N 2.3)
Thin ink leaders run from every space to game-drawn notes in empty sky and sea, positions solved by code; locked ones dotted to the needed upgrade.

- patches: ['Show leaders permanently only for free and changed spaces, the rest on hover.']
- cheapest_experiment: Mock the full 6-level, 8-wing case with real note texts.
- kill_criterion: Lines cross or text falls below about 12 px.
### C58 Dawn queue of townsfolk and buyer replaces people panel (F 3, N 3.3)
Newcomers and the day's buyer stand in a line on the path to the door; drag each person into a room or drag a relic onto a buyer.

- patches: ['Use the queue to show dawn arrivals with a count and send all on one click; keep the Yith in a window.', 'Keep a compact headcount and allow click-then-click besides dragging.', 'Show up to about 6 figures plus a game-drawn counter, allow click-then-click as well as drag, and set the buyer apart by size and place.']
- cheapest_experiment: Mock with 8 arrivals and one buyer on the path.
- kill_criterion: Assigning a normal dawn takes noticeably longer than the panel.
### C72 People live in the picture (F 3.3, N 3)
People panel replaced by figures standing in rooms they man, unassigned waiting on quay or kitchen table, moved by click-then-click.

- patches: ['Show at most 3 figures per group with a number beside them, and move people by clicking the group.', 'Show a name card on hover and keep a count of unassigned people.']
- cheapest_experiment: Mock a late day with 30 people in groups.
- kill_criterion: Counts cannot be read faster than in the panel.
### C3 Theatre-fold dollhouse with stacked wing tiers (F 3, N 3)
Front half swings open to the left as a door leaf, annexes sit on two tiers of timber brackets and quays on each side, upper annexes on stilts above lower sheds, all opened the same way.

- patches: ['Make the leaf a thin foreshortened sliver at the tower edge, or drop it and keep only the tiered brackets and quays.', 'Make the leaf a narrow foreshortened strip, or drop it and keep the two tiers.']
- cheapest_experiment: Layout sketch in rectangles with the leaf, 4 land and 4 sea wings on two tiers at 1280x720.
- kill_criterion: The leaf plus two tiers do not fit left of the tower without covering a clickable room.
### C30 3D asset pack rendered in Blender (F 3, N 3)
Low-poly interior packs block all rooms in every shape with one camera and light, rendered through a cel shader with ink outlines; generator only for hero objects.

- patches: ['Use 3D only for shell, shadow and layout, with heavy shadow masses, then repaint or add generated hero objects; check asset licences.']
- cheapest_experiment: Render one free interior pack room with outline shader next to the painted lighthouse.
- kill_criterion: Style match needs more than a day of shader work or still looks like 3D.
### C67 Board zooms into the lighthouse (F 3, N 3)
Clicking the lighthouse on the day map pushes the camera into the same tower, front wall fades to the cut, upgrade tags beside the lantern; board land and sea reused as backdrop.

- patches: ['Use the push-in and a cross-fade to a wider cut-away with matching outline, plus a separate backdrop in the same colours.']
- cheapest_experiment: Cross-fade between a board screenshot and the mock with aligned tower tops.
- kill_criterion: The change of width or viewpoint looks like a jump at any speed.
### C64 Zoom on click from emblem overview (F 3.7, N 2)
Overview shows room silhouettes with distinct colour and emblem; clicking zooms into a detailed view.

- patches: ['Use the hero object instead of an emblem and reuse the same art at double size.', 'The overview uses the hero object plus colour rather than an abstract emblem, and zoom is optional for building.']
- cheapest_experiment: One room shown at overview and at 3x from the same traced art.
- kill_criterion: The enlarged room adds nothing a player needs.
### C24 Three-slice stretchable room art (F 3.7, N 1.7)
Fixed central hero object, stretchable or repeatable wall segments and end caps, clipped to the tapering floor shape.

- patches: ['Let code draw the wall segments and caps and generate only the centre object.', 'Hide joins behind posts or beams and let code draw the stretch segments instead of the generator.']
- cheapest_experiment: One room with hero plus code-made repeated wall at three widths.
- kill_criterion: Repeats or seams are obvious at 1600x900.
### C4 Isometric or three-quarter cutaway, terraced headland (F 2, N 2.7)
Camera looks slightly down and from the side; wedge-shaped floors, rocky headland forms terraces at different depths with cut boxes as annex slots; free ones show survey stakes, locked ones bramble or sea.

- patches: ['Use one fixed isometric cell drawn by code or Blender for every space, and generate only single props in that angle using a rendered guide image.', 'Use a mild downward tilt, code-drawn shells and only single props from the generator.', 'Use a mild fixed oblique projection drawn by code for shells and terraces; generated props are single objects made from one reference angle.']
- cheapest_experiment: Generate 8 props with the same isometric guide image and place them in one code-drawn isometric cell.
- kill_criterion: Fewer than half of the props share a believable angle without hand correction.

## radical (28)

### C14 Hero object breaks out of the wall (F 5, N 4)
Each room is one oversized hero object at constant size allowed to poke through cut wall, window or slab into open air (mirrored by side), over a neutral shell with only filler or width changing; the silhouette reads at any width and shows what is built.

- cheapest_experiment: Generate 13 hero objects and place random room combinations in a 6-level mock by script.
- kill_criterion: More than a few random combinations show heroes colliding or hiding a neighbour's state.
### C53 Overturned ship hulls as wings (F 4, N 5)
Wings are cross-sectioned salvaged hulls; one curved rib frame per side mirrored and scaled hides fit errors; free are bare ribs, locked are half-buried wrecks.

- cheapest_experiment: Generate one hull cross-section and put three room pictures behind it.
- kill_criterion: Rooms lose their key object to the curved frame or the hull is not recognised.
### C59 Relic as bait: buyers invisible until offered (F 4, N 5)
Player drags the relic to sea, window glass or sky and the landscape answers with the matching buyer (boat, Yith reflection, night-gaunts); faint hints mark availability; 6 overlays.

- patches: ['Add a permanent clear marker at each place once the buyer is available, and full appearance when the relic is lifted or its marker clicked.', 'Highlight the three places strongly on arrival and while a relic is held.', "When a relic is held or selected, all available answer zones glow and show the buyer's shape; a faint constant sign remains otherwise."]
- cheapest_experiment: Clickable mock with a relic icon and three responding zones.
- kill_criterion: A new player does not find the zones without instruction.
### C60 Buyers as changes to the picture's medium, weather and planes (F 4, N 5)
Each buyer acts on a different layer or plane rather than occupying a slot: smugglers on the sea or horizon (lifted sea edge, sail from fog), the Yith as a hole or frozen desaturated window into another age in the sky, Nodens in sky or water column as night-gaunt shapes or a huge dim form; clickable overlays by mask and tint.

- cheapest_experiment: Mock the Yith window as a masked desaturated second backdrop in the sky.
- kill_criterion: Players take the effects for decoration or weather and never click.
### C22 Self-contained room capsule delivered into a hollow (F 4.3, N 4.3)
Each room is a prefabricated capsule or cabin with its own outline and beams, craned into a larger hollow or set on a wing platform (with legs and roof); gaps are honest scaffolding, ropes and shoring; about 75-100 percent scaling.

- cheapest_experiment: Generate 4 capsules with a guide outline and drop them in floor and wing hollows.
- kill_criterion: The tower reads as a shelf of boxes or the frames waste too much of the small space.
### C50 Anatomy plate: detached annex lobes (F 3.7, N 4.7)
Narrow tower spine; each annex floats as a cut lobe at its own height, connected by gangway, rope-way or pipe to its floor level, sea lobes on chains.

- patches: ['Support each lobe on a rock ledge, bracket or pile, and keep the plate style only in connections and labels.', 'Ground each lobe with a visible stilt, crane or chain, land ones left and sea ones right.']
- cheapest_experiment: Place 8 lobe shapes around a narrow tower with connectors.
- kill_criterion: It reads as a diagram, or the narrow spine cannot show floor rooms.
### C7 Bent cut line: openness equals state (F 4, N 4.3)
A torn cut edge bites wide at built floors, narrows to a stair slot at free floors and leaves stone intact with a stair window at locked ones; three tear masks per floor.

- patches: ['Never close fully: at locked floors keep a stair-wide slot open so the cut is continuous from ground to lantern.', 'Keep a continuous narrow cut with the stair from ground to lantern, and vary only its width by state.', 'The stair slot runs unbroken from ground to lantern at every state, so the whole tower is always cut; locked floors keep stone beside that slot with a visible stair behind.']
- cheapest_experiment: Three polygon masks over one 6-level mock with mixed states; show for 3 seconds and ask which are built, free, locked.
- kill_criterion: Viewers misread free as locked, or the outline looks like broken shapes when states alternate.
### C11 Tilted cut: equal openings per floor (F 4.3, N 4)
Cutting plane tilts, shaving a sliver at the base and opening deeper toward the top, so every floor's visible window is the same size; one 13-picture set.

- cheapest_experiment: Mock 6 equal windows in the tapered tower and measure the size.
- kill_criterion: The common window is so narrow that lower floors look wasted and rooms do not read.
### C40 Corbelled oriels widen narrow floors (F 4.3, N 4)
Taper kept in stone, but a built high room pushes out a cut-away timber oriel or bracketed balcony, giving nearly lower-floor width.

- cheapest_experiment: Add one oriel card to three upper floors in the mock.
- kill_criterion: The lighthouse outline is no longer recognised with three orielled floors.
### C17 Wall-of-tools collage (F 4, N 4)
Viewer faces the back wall; room is an irregular collage of wall-hung single objects packed like a printer's tray until full; about 5 items per room from object sheets.

- cheapest_experiment: One generated sheet per room for 3 rooms, cut and packed by script in three sizes.
- kill_criterion: Rooms are not distinguishable at actual pixel size.
### C19 Identity drawn by code: architectural section, colour, shape (F 4, N 4)
Code draws each room's distinct section, window shape, ceiling silhouette and signature colour procedurally, regenerating exactly for any size; only one small painted emblem or hero prop per room.

- cheapest_experiment: Draw three rooms procedurally in Godot next to the painted lighthouse.
- kill_criterion: The owner sees programmer art, not illustration.
### C47 Geological section and burrows: annexes in rock (F 4, N 4)
Frame cut through cliff and soil; annex slots are rock niches, caves and tunnel-connected chambers at several depths under irregular rock masks hiding edge mismatches; free as unexcavated outlines, locked as solid rock; the Yith in a fossil fissure.

- patches: ["Keep some above-ground sheds, dig left niches in land and open right niches to the sea at the tower's sides.", 'Place niches in the cliff to the left and right of the tower at or above its base, with door fronts visible at the surface.']
- cheapest_experiment: Mask three room pictures into irregular niches on a painted rock section.
- kill_criterion: Tower height falls so far that floors drop under 60 px, or Observatory looks absurd.
### C75 Rope hoist as upgrade progress (F 3.7, N 4.3)
Full-height hoist beside the stair with notches marking beam levels; clicking buys the next beam, an oil barrel rides up, notch position shows progress.

- patches: ['Hang a thin rope outside the wall with three marks, raise a lens crate for beams, and keep oil on a separate tank.', 'Mount it on the outer wall and combine it with the clickable lantern.', 'Run the hoist outside the tower wall, with notches level with the locked floors.']
- cheapest_experiment: Add the outside rope to the mock and ask what it means.
- kill_criterion: Players do not link it with beam upgrades or it collides with wings.
### C15 Mirror-in-the-water reflection (F 2.7, N 5)
Intact tower with a narrow cut; the tide pool carries an enlarged rippled reflection showing rooms in full; buyers appear only in the reflection.

- patches: ["Keep the full cut-away in the real tower and use the pool only for buyers and a hovered room's upright image.", 'Make the real tower fully cut and use the pool reflection only for the buyers.', 'Cut the real tower normally and use the pool reflection for only what is not there: buyers and hints about the coming night.']
- cheapest_experiment: Mock with tower at half height and a rippled lower copy.
- kill_criterion: Rooms in the reflection need more than 3 seconds to read or the tower height falls below about 250 px.
### C46 Ship-like stone mole with deck bays (F 3.7, N 4)
Tower left of centre, a mole runs out to sea with two decks of cut bays, land annexes terrace up the hill; each buyer docks at own point.

- patches: ['Shorten the mole to two bays by two decks and move the build list off the right side.']
- cheapest_experiment: Mock two decks of two bays each beside the tower.
- kill_criterion: The mole outweighs the lighthouse or reads as a ship.
### C62 Buyers occupy a free space for the day (F 3.7, N 4)
An arriving buyer takes a visible free or locked space (sea wing, empty floor, top floor), or leans over a built room's window if none; 3 pictures in room format.

- patches: ['Use it only on the arrival day in a locked space or at a window, then move the buyer to a permanent marker.', 'Let the buyer yield to building, and move to a fixed spot after the first day.', 'The buyer camps in a free or locked space without blocking it, moves on if the player builds there, and falls back to the doorstep.']
- cheapest_experiment: List slot use over days 3-8 for a normal build and mock one occupied floor.
- kill_criterion: The visit forces the player to delay a build or is read as a built room.
### C12 Unrolled wall ribbons (F 2.3, N 5)
Round wall unrolled floor by floor as curling stone ribbons over sea and sky carrying each room's objects; curl absorbs width differences.

- patches: ['Unroll only slightly past the tower outline, with the curl drawn as two reusable end-cap cards and flat art between them.', 'Keep a standing cut tower with the stair as spine and let a short ribbon unroll from each level.', 'Keep the cut tower with stair core in place, and let each ribbon peel off from its floor to the side, curl length absorbing size.']
- cheapest_experiment: Rectangle mock with 6 ribbons and 8 wings to check overlap.
- kill_criterion: Ribbons and wings overlap at 6 levels, or viewers do not see a lighthouse.
### C56 The stair carries the labels (F 3.3, N 4)
Each flight ends in a landing with a blank door plate for name and state; free landings an open door, locked flights missing steps, wing plates on covered walkways.

- patches: ['Put only an icon or state on the plate and show the full name on hover or in a short band.', 'Keep the full flight drawn as unfinished frame on locked levels.']
- cheapest_experiment: Render the longest names on 70 px plates.
- kill_criterion: Names do not fit and icons are misread.
### C63 Summoning object swings the camera to the buyer (F 3.3, N 4)
Three objects on the gallery rail (lantern, stopped clock, sea horn) pan the camera to shore, a frozen sepia copy of the tower, or the sky, where the buyer is shown large.

- patches: ['Mark an available object clearly with motion and a small sign of the buyer in the main view.', 'Use overscan of the same backdrop and a short, skippable pan; objects on the rail glow when their buyer is available.']
- cheapest_experiment: Pan between the mock and one buyer picture in Godot.
- kill_criterion: Rail objects are under about 40 px or the repeated pan annoys on a daily action.
### C71 Rock storeroom as build list (F 3, N 4.3)
The build list is a cellar storeroom under the tower where unbuilt rooms are tagged crates dragged or clicked up into a free space.

- patches: ["Let the room's hero object stick out of each crate, and show price and needs on hover.", 'Show a compact cellar that opens enlarged when a free space is chosen.', "Mark crates with each room's hero object poking out, use a two-row strip and show price by game text on hover."]
- cheapest_experiment: Mock 12 crates in a 110-140 px high cellar.
- kill_criterion: Rooms are not identified without hovering each crate.
### C8 Helical cut following the stair (F 2, N 5)
Wall peeled along a spiral ribbon from door to lantern so the opening is the staircase; rooms are vignettes in tilted openings at three scales, shell painted per level count.

- patches: ['Generate the ribbon from a parametric curve in code, always show it on the front face, and hold room cards upright inside the slanted opening.', 'Widen the ribbon until each level shows a full room bay, with code-made masks for 4, 5 and 6 levels.', 'Tilt only the outline of the ribbon while each floor slab stays level; widen the ribbon at each room to a bay; paint the shell as repeatable turns for 4 to 6 levels.']
- cheapest_experiment: Script the ribbon for 4 and 6 levels and measure the largest upright rectangle in each opening.
- kill_criterion: Any opening holds less than about 150x70 px, or the stair and rooms cannot both be seen.
### C10 Gull's-eye round trays (F 3, N 4)
High camera, tower lifted apart into floating circular trays on one spiral stair; every room is a disc at identical proportion that scales uniformly; wings are discs on terraces or piers.

- patches: ['Keep gaps small and draw a cut wall rim, continuous stair, gallery and lantern through all trays.', 'Keep ghosted wall rings and the lantern cap joining the trays, with small gaps, so it still reads as one cut lighthouse with the stair through it.']
- cheapest_experiment: Generate 6 round-room dioramas from one ellipse guide and stack them on a drawn spiral stair at 1280x720.
- kill_criterion: Six trays cannot stack without hiding each other, or the discs differ visibly in tilt.
### C13 Two half-cuts: room and outlook (F 3, N 4)
Tower sliced into land and sea halves hinged like a book with the stair as spine; left leaf holds room, right leaf its outlook; 13 + 5 pictures.

- patches: ['Make the outlook half a narrow strip of windows and give the room half most of the width.', 'Give the room leaf about two thirds of the width and keep the outlook to a narrow strip.', "Make the room leaf about 70 percent and the outlook leaf a narrow strip that also carries state, notes and buyers' omens."]
- cheapest_experiment: Rectangle layout with both leaves, 4+4 wings and the current panels removed.
- kill_criterion: Less than about 200 px remains on either side for wings.
### C29 Pre-bake from prop kit with img2img repaint (F 3, N 4)
Code assembles each room from the prop kit into every space shape, img2img repaints each composite into a unified picture, owner approves one contact sheet per room.

- cheapest_experiment: Hand-collage one room in three shapes and repaint each at three strengths.
- kill_criterion: No strength both unifies the picture and keeps objects and room edges in place.
### C39 Natural room heights re-stack the tower (F 3, N 4)
Each room has its own height (tall Library, low Powder store); slabs re-stack when built and stair steps adjust, giving a unique silhouette per run.

- patches: ['Use two height classes only and normalise the total to the fixed tower shaft; draw the stair in code.', 'Limit to two or three height classes and normalise to a fixed total height.', 'Use three height classes normalised to the available height, and fix heights once built.']
- cheapest_experiment: Script all 6-room picks with two height classes and check minimum row height.
- kill_criterion: The minimum row falls below about 60 px in realistic picks.
### C44 Stair as route map to branching annexes (F 3, N 4)
Off-axis fat stair carries lanterns, sign-posts and boards showing status on landings; gangways branch from landings and ground like metro lines to annexes at different heights.

- patches: ['Use a fixed table of branch points per slot and keep only one sign shape per landing.', 'Fix two or three gangway heights and make the stair slimmer than the rooms.']
- cheapest_experiment: Rectangle mock with 6 landings and 8 annexes in fixed slots.
- kill_criterion: Gangways cross rooms, labels or each other in the full case.
### C76 The lighthouse goes on downwards into the rock (F 3, N 4)
The cut continues below ground: the spiral stair goes through the rock into cellars and a sea cave, mundane rooms sit above ground and occult ones settle below, and the cave with its tide pool is where the buyers come: smugglers by boat, the Yith's window on the rock wall, Nodens' servants from the abyss.

- patches: ['Place cellars and cave beside the shaft as annex slots, limit depth to one or two tiers, make occult-below only a visual hint, and use full-screen art.', 'Make depth a visual preference only, let any room stand anywhere, and limit the rock to a cellar and one cave.', 'Depth is a preference and mood tint, not a restriction; the 4 to 6 tower levels stay above ground, and the rock holds a shallow cave plus stair.']
- cheapest_experiment: Rectangle mock of 6 levels plus two underground tiers at 1280x720 with three real room pictures.
- kill_criterion: Rows fall below about 60 px with the panels removed.
### C9 Worm's-eye tower (F 2, N 4.7)
Low camera looks up; floors show ceilings and hanging things, rooms recognised by 13 hanging clusters that scale smaller with height, stair seen from beneath.

- patches: ['Use a mild upward tilt in which only the ceilings of upper floors show, and keep one standing hero object per room beside the hanging cluster.', 'Use a mild upward view only, with hero objects near the cut edge as well as hanging.', 'Use a mild low angle: ceilings visible only from the third level up, floors flat below, and hanging hero objects as a supplement to one floor-standing prop.']
- cheapest_experiment: Mock three floors with hanging clusters at the correct top-floor scale.
- kill_criterion: The top floor cluster is under about 50 px high or rooms are not told apart.

## contested (0)


## graveyard (0)


## unverified (0)


## Hybrids: safe (0)


## Hybrids: adjacent (4)

### H2 Hero, crew and filler: three-layer rooms on a code-drawn shell (C14+C18+C31+C32+C16) (F 5, N 3)
Code draws every space's shell (tapered curved wall, floor, beams, stair cut-out, window, room tint) from polygons, then places one hero object per room at constant scale that may poke out through the cut edge, one signature inhabitant reused from board unit sprites at constant human scale, and small shared filler props dropped by priority as width shrinks, so no picture is ever stretched; about 13 heroes, 5-6 new figures and 20 shared props, roughly 40 single objects on white, which is what the generator does best.

- cheapest_experiment: Generate heroes and 6 shared props for 3 rooms (Library, Boathouse, Sigil room). Compose them by script into a wide floor, a narrow top floor and a wing at real size with one board sprite each, and show the 9 cells to the owner.
- kill_criterion: The composites look like stickers on a box (owner rejects the look), or 2 of the 3 rooms are not recognised without a name in the narrow space.
### H7 Whole-tower overview with a brass loupe and a build fan (C65+C5+C69+C54+C33) (F 3, N 3.7)
In the full cut-away each room is read by a strong silhouette against a lit back wall, one colour accent and one small moving part, while hovering or clicking shows the same layered art at double size in a round brass loupe over the sea side; clicking a free space opens a fan of room miniatures at that spot and thin ink leaders carry names and notes into empty sky, so side panels disappear; one 13-room set painted at loupe resolution serves overview, loupe and fan, with code fading fine detail in the overview.

- patches: ["Show the loupe on click only and place it on the side opposite the selected space. Let the fan show only rooms allowed in that slot, as a scrolling tray with price and lock state, and move people into a collapsible drawer. Paint at about 3x the overview size, and make a hand-checked simplified overview by hiding the traced art's detail layers, not by blurring.", 'Require the overview alone to pass room recognition, with the loupe as extra detail. Dock people in a thin bottom strip, group the 13-room fan by role or let it scroll, show leaders only for the hovered space, and move the loupe to whichever side does not cover the selection.', "The overview must succeed alone, so the loupe is a bonus, not the way to recognise a room. Dock the loupe in a fixed place over the sea so it never covers what is being pointed at, and use it also as the room detail and assign-people panel, so people management keeps a home when side panels go. Fan shows only the rooms that fit the clicked space, in at most two rows; reduce overview detail by code using the layered art's detail layer."]
- cheapest_experiment: Click-through mock with 2 traced rooms: overview cell of about 180x60 with detail layers off, the same room in a 2x loupe, and a tray listing all rooms that fit one slot with real texts.
- kill_criterion: Rooms are not recognised in the overview without opening the loupe, or the tray with prices and requirements needs more space than today's build list.
### H1 Iceberg lighthouse with terraces, burrows and a buyers' cave (C49+C76+C47+C51+C61) (F 3.3, N 3)
Straight side cut with the ground line at about 60 percent of the frame height: tower with 4-6 floors above, the spiral stair continuing down through the rock to one sea cave; land annexes are cut sheds and rock niches at two depths on the left, sea annexes are pile decks and grottoes on the right, free slots are chalk outlines and locked ones solid rock or boards, and the cave holds three fixed stations (jetty for the smugglers, a crystal time window in the rock wall for the Yith, a tide pool with the sea horn for Nodens) that light up when a buyer is available; about 1 rock backdrop, 6 shells, 3 buyers and 13 room sets.

- patches: ['Put the ground line at 75-78 percent and make the cave a shallow, wide band under the sea side (about 110-130 px), with the info strip moved or overlaid. Shorten the lantern and move the lighthouse upgrade panel off the picture. Draw the stair as repeated code-placed segments that continue into the rock. Paint the rock as one backdrop with niche holes masked by code, not as edge-matching pieces. Limit rock niches to 2 a side plus 2 surface sheds.', 'Put the ground line at 72-75 percent, sink the ground-floor room partly into the rock, and make the cave a wide shallow band beside and below the tower base. Keep every floor at least 70 px high at 6 levels. Burrows use the same cell proportions as sheds, so any room fits.', 'Give the frame the full 720 px height, put the ground line at 68-72 percent, and use the cave as a wide low vault offset toward the sea rather than a deep shaft. Paint the rock as one backdrop with 8 pre-cut niches at fixed anchors, covered by rock or board plugs while locked, so nothing has to match edges at run time. Use two scales of story: rooms in niches may be wider than tower floors, so the wings become the readable large rooms. Keep daylight entering the cave from the sea mouth so it stays a day scene.']
- cheapest_experiment: Grey-box layout in Godot or HTML at 1280x720 with 4 and 6 levels, 4 annexes a side, the cave and the existing panels. Measure the clear height of each room cell, then drop in one generated backdrop.
- kill_criterion: With 6 levels, room cells stay under about 56 px high or the three cave stations are under about 90 px wide even after the panels move.
### H8 Contact-sheet factory: composed from props, repainted per space, approved by exception (C29+C28+C16+C25) (F 3, N 3)
Spaces are normalised to four shapes (wide floor, middle floor, narrow top floor, wing); a script lays out each room's approved props with the hero in a safe heart area, img2img repaints each layout into one unified picture with several seeds, an automatic check rejects results whose edges or hero drifted, and the owner sees one sheet per room with four shapes side by side; 52 final pictures but only 13 approvals and a few dollars of GPU, while the raw prop composite ships as a fallback for any shape not yet approved.

- patches: ['Build the H2 composites first and treat repainting as an optional pass, only for rooms the owner finds sticker-like. Fix geometry by low img2img strength, and re-apply the code mask and shell after repainting so edges always match. Paste the original hero back if it drifts. Start with two shapes (wide and narrow/wing) and add others only where cropping fails. Ship repainted finals as flat images and trace only the hero.', 'Fix the four shapes as inner safe windows, with code-drawn masonry absorbing the remaining taper. Repaint only the room interior and never the edges, and ship H2-style composites first, repainting only rooms and shapes where the composite looks weak.', 'Use low-strength img2img with the hero area masked and composited back from the approved original, so the hero cannot drift and the automatic check only has to police edges, which the shell or lip overlays cover anyway. Start with 2 shapes (wide and narrow) and derive the middle floor and wing by cropping; repaint only shapes where the composite looks poor. Trace only picked sheets, since tracing 52 pictures is the hidden cost.']
- cheapest_experiment: Take 2 rooms' prop composites in 4 shapes, run img2img at 3 strengths with 8 seeds each (192 pictures, about 0.25 USD), and compare the best sheet with the raw composites.
- kill_criterion: No strength both unifies the picture and keeps the hero and edges in at least 1 of 8 seeds per shape, or the owner sees no clear gain over the raw composite.

## Hybrids: radical (4)

### H3 Bite-shaped cut: the torn stone edge is both state and seam cover (C7+C6+C11+C35) (F 4, N 4)
The wall is torn open floor by floor: built floors have a wide bite with a warm furnished room, free floors a medium bite showing bare stone with a chalk plus, locked floors stay closed stone with only a slot showing the spiral stair and a padlocked shutter; the bite cuts deeper toward the top so all built openings have the same size despite the taper, and wings use the same bite, so one oversize picture per room fits everywhere under masonry-lip overlays; 13 rooms plus about 9 masks and lips.

- patches: ['Give locked floors a tall stair slot plus a smaller bite showing a dark, boarded interior, so the tower is cut from ground to lantern in every state. Give each floor its own bite width, with pictures painted around a safe central heart area and spare margin, instead of forcing equal sizes. Generate lips as separate torn-stone cards on white and trace them once. Make click areas the full floor row, not the bite.', 'Run a continuous full-height cut over the stair shaft from ground to lantern on every floor. Give locked floors a narrow but real cut into a dark, boarded room volume. The bite width then only encodes locked, free or built. Cap the equal opening size by the narrowest top floor.', 'Make the tear a clean graphic-novel cutaway edge (ink line, lit stone thickness, no rubble or cracks) so it reads as drawing convention, not damage. Keep the stair as a continuous visible column through every level, locked ones included, and show locked floors as a dim cut section behind shutters rather than closed wall. Animate the bite opening when a room is built.']
- cheapest_experiment: Take the board lighthouse scaled up, hand-cut 3 bite masks (built, free, locked) with lips, put one generated oversize room picture behind them on the bottom, middle and top floor and in one wing, and view at 1280x720.
- kill_criterion: The tower reads as war-damaged rather than as a cut-away, or the lips eat more than about 25 percent of the row so the room is not recognised.
### H4 Equal cells by architecture: oriels aloft, lean-tos and stilted sheds beside (C40+C52+C3+C20+C43) (F 4, N 4)
The building is designed so every space contains the same clear room cell: a continuous stair column runs up one side of the tower, narrow upper floors push out a bracketed timber oriel once built, and wings are cut-open lean-tos and stilted sheds in two tiers reached by stair landings; each room is painted once at that cell size, and leftover width is code-placed masonry, barrels or a window; the silhouette grows with every build, free floors show bare brackets and locked ones a shuttered wall; 13 rooms, about 8 shells and 5 fillers.

- patches: ['Keep a visible helical stair in the side column with a landing at each floor. Limit oriels to the top 2-3 floors at modest overhang and on alternating sides, and set the common cell from the largest size that needs only a small overhang.', 'The brief wants spaces to differ in size, so keep the clear cell identical but let the shell around it differ visibly (oriel, lean-to, stilted shed) with extra-width fillers. Keep oriels modest, alternating left and right, so the tapered tower outline from the board stays recognisable, and wrap the stair column as a visible helix in a cut stair drum.']
- cheapest_experiment: Grey-box with equal cells: 6 levels, 4 wings a side in two tiers, stair column, existing right panel. Then place 2 generated rooms and 1 oriel frame in several positions.
- kill_criterion: The equal cell must fall below about 130x60 px to fit 6 levels and 8 wings, or the silhouette with all oriels no longer reads as the board's slim lighthouse.
### H5 The tower that grows: masonry rings, ghost levels and a hoist (C37+C36+C75+C74+C39) (F 4, N 4)
The lantern is a separate cap over stackable tapered ring cards, each with its own stair segment; missing levels are open scaffolding with a stair stub between the last floor and the cap, a full-height hoist beside the tower shows beam-level notches and the oil tank, and clicking the lantern buys the upgrade, after which the hoist lifts stone and the scaffold fills in as a real free floor; the screen needs no upgrade panel and stays correct for 4-6 levels with about 6 rings, 2 scaffold cards, a cap and a hoist.

- patches: ["Do not generate rings separately: paint one full 6-level tapered tower and slice it by code along straight string courses, which hide the seams. Scaffolding and the cap are separate cards. Keep the top position fixed by reserving the scaffold's height from day one, so total height does not change. Clicking the lantern or hoist opens a small popup with price, beams, oil and flare. Pair with H2 or H4 for the rooms.", 'Ghost levels must keep the whole lighthouse visible: draw scaffold with a continuous stair stub so the lantern never seems to float, and fix the frame for 6 levels so nothing rescales when the tower grows. Cut rings from one approved tower painting instead of generating them separately, so edges match by construction. Show the upgrade price and oil in a small game-drawn tag at the lantern on hover, with a persistent marker for discoverability. Check that the board lighthouse also reads as the same building.']
- cheapest_experiment: Slice one generated or enlarged tower painting into rings and show the 4, 5 and 6 level states side by side with a scaffold card and a hoist.
- kill_criterion: Seams or taper jumps are visible at 1x, or viewers read the scaffold as damage or a free floor instead of a locked level that the lantern upgrade opens.
### H6 Living coast: buyers arrive in three different media and wait on the stair (C60+C57+C61+C59+C45) (F 4, N 4)
The tower stands left of centre so sea and sky get room: each buyer is absent until his day, then changes his own part of the scene (a smugglers' boat comes out of the fog to the jetty, a desaturated time window opens in a stair-landing frame with the Yith inside, night-gaunts perch on the gallery beside the sea horn), and afterwards leaves a permanent summon object there (signal lamp, stopped clock, horn); picking up a relic makes all available spots glow as drop targets; 3 buyer scenes plus 3 objects, independent of the room kit.

- cheapest_experiment: Paste three generated buyer cards into the grey-box at real size, with all sea wings built, and ask someone new to point at the buyers within 3 seconds.
- kill_criterion: The Yith window or the night-gaunts are not found within 3 seconds, or the boat overlaps sea wings when all are built.

## Hybrids: contested (0)


## Hybrids: graveyard (0)


## Hybrids: unverified (0)
