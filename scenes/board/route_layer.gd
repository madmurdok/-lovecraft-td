class_name RouteLayer
extends BoardLayer
## LT-174 (LT-168 §6.1 I5, LT-18 §11 P2): the route highlight. By day (BUILD) the routes the
## next wave's groups will walk, one line through the cell centres from the entry to `L` each,
## on the ground (in GroundRoot, right above the MapLayer, so it drapes over the b2 board).
## The routes come from SimReader.planned_routes() and are re-queried only on ROUTE_PLANNED
## (LT-172 §3: a lean event, readers re-query the cells). A v1 map never emits it, so a v1
## board draws nothing here. Reads the sim; writes nothing.
## LT-244 (docs/design/LT-244-innsmouth-town.md §3): a land route whose entry is in column 0 of a
## town map (TownRules.is_town_route) starts at its street's west end (the town's west edge,
## DEPTH + HEATH cells out), so the line runs on through the town street onto the board.

const LINE_CELLS := 0.16  ## line width (cells)
const DOT_CELLS := 0.18  ## radius of the entry dot (cells)

## The planned routes as last re-queried: {"id": String, "cells": Array[Vector2i]} each.
var routes: Array[Dictionary] = []


## ROUTE_PLANNED: re-query the routes and redraw; every other event is ignored.
func on_event(ev: SimEvent) -> void:
	if ev.type != SimEvent.Type.ROUTE_PLANNED or game == null or game.reader == null:
		return
	routes = game.reader.planned_routes()
	queue_redraw()


## Whether the routes show now: there are some and it is day (the build phase).
func shows() -> bool:
	return has_sim() and not routes.is_empty() \
		and game.snapshot.phase == SimEnums.Phase.BUILD


func _draw() -> void:
	if not shows():
		return
	var m := game.snapshot.map
	var grid := m.grid
	var w := view.cells_to_px(LINE_CELLS)
	for r in routes:
		var cells: Array = r["cells"]
		if cells.is_empty():
			continue
		var pts := street_px(m, str(r.get("id", "")))
		for c: Vector2i in cells:
			pts.append(view.ground(grid.centre(c)))
		if pts.size() >= 2:
			draw_polyline(pts, BoardPalette.COLOR_ROUTE, w, true)
		draw_circle(pts[0], view.cells_to_px(DOT_CELLS), BoardPalette.COLOR_ROUTE)


## LT-244: the street of town route `id` on `m` in board px, west end first, without its last
## point (the entry centre, the route's own first cell); empty for any other route.
func street_px(m: MapDef, id: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var st := TownRules.street_points(m, id, TownRules.DEPTH + TownRules.HEATH)
	for i in st.size() - 1:
		out.append(view.ground(st[i]))
	return out
