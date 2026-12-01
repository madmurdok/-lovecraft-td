class_name RouteLayer
extends BoardLayer
## LT-174 (LT-168 §6.1 I5, LT-18 §11 P2): the route highlight. By day (BUILD) the routes the
## next wave's groups will walk, one line through the cell centres from the entry to `L` each,
## on the ground (in GroundRoot, right above the MapLayer, so it drapes over the b2 board).
## The routes come from SimReader.planned_routes() and are re-queried only on ROUTE_PLANNED
## (LT-172 §3: a lean event, readers re-query the cells). A v1 map never emits it, so a v1
## board draws nothing here. Reads the sim; writes nothing.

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
	var grid := game.snapshot.map.grid
	var w := view.cells_to_px(LINE_CELLS)
	for r in routes:
		var cells: Array = r["cells"]
		if cells.is_empty():
			continue
		var pts := PackedVector2Array()
		for c: Vector2i in cells:
			pts.append(view.ground(grid.centre(c)))
		if pts.size() >= 2:
			draw_polyline(pts, BoardPalette.COLOR_ROUTE, w, true)
		draw_circle(pts[0], view.cells_to_px(DOT_CELLS), BoardPalette.COLOR_ROUTE)
