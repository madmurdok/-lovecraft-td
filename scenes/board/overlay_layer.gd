class_name OverlayLayer
extends BoardLayer
## LT-84 (LT-65 §3.4): the selection overlay, drawn last of the board layers: the selected
## cell's outline, the hovered build-list tower's ghost letter (LT-61 §7), the range ring
## and the dead-zone ring (LT-48); LT-66 §4: a ring round the monster card's enemy.
## Reads `board.selection` (SelectionModel, owned by the
## Game; the panels write it) and the sim; writes nothing.
## LT-128 §1: the outline and the rings lie on the ground (draw_ground, the GroundOverlay,
## under the figures); the ghost letter (LT-217: the lighthouse "L" is dropped,
## Lighthouse3D shows it) is upright and stays in _draw, on top of the figures.

const COLOR_SELECT := Color(1, 1, 1, 0.8)
const GHOST_GLYPH_ALPHA := 0.55  ## LT-61 §7: the selection's ghost letter
const DEAD_ZONE_DASH := 5.0  ## px per dash of the selected tower's dead-zone ring


## Upright: the ghost letter of the hovered build-list tower, at a tile's centre as seen
## (view.cell_centre). LT-217: the lighthouse "L" is gone, Lighthouse3D marks the building.
## LT-213 §6: a tower with a card shows the card at GHOST_GLYPH_ALPHA on a ghost plinth instead.
func _draw() -> void:
	if not has_sim():
		return
	var sel := board.selection
	var m := game.snapshot.map
	if m.grid.contains(sel.cell) and not sel.glyph.is_empty():
		if board.entity_layer.draw_ghost_building(self, sel.cell, _glyph_tower(sel.glyph),
				GHOST_GLYPH_ALPHA):
			return
		# LT-61 §7: placed like EntityLayer._draw_tower's letter (LT-128 §3.1, S11 F5: at the
		# tower's figure scale k, offset k * GLYPH_OFFSET and its font size)
		var k := view.figure_scale(view.grid.centre(sel.cell))
		draw_string(ThemeDB.fallback_font,
			view.cell_centre(sel.cell) + EntityLayer.GLYPH_OFFSET * k, sel.glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, EntityLayer.figure_font_size(16, k),
			Color(COLOR_SELECT, GHOST_GLYPH_ALPHA))


## LT-213: the id of the configured tower drawn with `glyph` (glyphs are unique, LT-47), or "".
func _glyph_tower(glyph: String) -> String:
	for id: String in game.reader.config.towers:
		if game.reader.config.towers[id].glyph == glyph:
			return id
	return ""


## LT-128 §1: the ground half on `ci` (the GroundOverlay): the shown monster's foot ring, the
## selected cell's outline, its range ring and dead zone. It runs after EntityLayer._draw in
## a frame (Board._draw), so the foot ring reads this frame's `board.last_pos`.
func draw_ground(ci: CanvasItem) -> void:
	if not has_sim():
		return
	var sel := board.selection
	if sel.enemy_id != 0 and board.last_pos.has(sel.enemy_id):  # LT-66 §4: the shown monster
		# LT-126: a ground ring at the foot (G; §1.2 leaves foot ellipse vs body ring to the owner)
		view.ring(ci, board.last_pos[sel.enemy_id], Board.PICK_RADIUS, COLOR_SELECT, 2.0, 32)
	if game.snapshot.map.grid.contains(sel.cell):
		view.outline_cell(ci, sel.cell, COLOR_SELECT, 2.0)
		if sel.range_cells > 0.0:
			var sc := game.snapshot.map.grid.centre(sel.cell)
			view.ring(ci, sc, sel.range_cells, COLOR_SELECT, 1.0, 48)
			var dz := selected_dead_zone()
			if dz > 0.0:  # LT-48: the dead zone, a dashed ring over a faint fill
				ci.draw_circle(view.ground(sc), view.cells_to_px(dz), Color(BoardPalette.COLOR_LEAK, 0.08))
				_draw_dashed_circle(ci, sc, dz, Color(BoardPalette.COLOR_LEAK, 0.7))


## LT-48: the min_range (cells) of the tower on the selected cell while its range ring
## shows; 0 when none.
func selected_dead_zone() -> float:
	var sel := board.selection
	if sel.range_cells <= 0.0 or not has_sim():
		return 0.0
	var t := game.snapshot.tower_at(sel.cell)  # LT-76, LT-85
	return TowerRules.dead_zone(t.stats) if t != null else 0.0


## A dashed ground ring on `ci` (centre and radius in cells), dashes DEAD_ZONE_DASH px long.
func _draw_dashed_circle(ci: CanvasItem, c_cells: Vector2, r_cells: float, color: Color) -> void:
	var n := maxi(8, int(TAU * view.cells_to_px(r_cells) / (DEAD_ZONE_DASH * 2.0)))
	for i in n:
		var a0 := TAU * float(i) / n
		view.ring(ci, c_cells, r_cells, color, 1.5, 3, a0, a0 + TAU / n * 0.5)


## LT-70 §5: the BUILD preview for tower `t`: the selection's cast when it is day (BUILD), a
## caster is selected (cast, range_cells) and `t` is another tower whose centre is in that
## radius (LightRules.covers, the sim's own test); "" otherwise, and always at night, where
## the real tint shows. EntityLayer tints the tower plate with it.
func preview_cast(t: TowerRecord) -> String:
	var sel := board.selection
	if sel.cast.is_empty() or sel.range_cells <= 0.0 or not has_sim():
		return ""
	var s := game.snapshot
	if s.phase != SimEnums.Phase.BUILD or not s.map.grid.contains(sel.cell) \
			or t.cell == sel.cell:
		return ""
	var covered := LightRules.covers(s.map.grid, sel.cell, sel.range_cells, t.centre)
	return sel.cast if covered else ""
