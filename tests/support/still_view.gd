class_name StillView
extends BoardView
## LT-203: a test view with depth 0 everywhere and figure_scale 1 (the drawn size), for spy
## boards that call EntityLayer._draw_figures outside a draw: the tie order (kind, then
## snapshot order) decides, and no draw_set_transform runs outside _draw. The projection and
## every other role stay the real (default camera) ones.


func depth(_p_cells: Vector2) -> float:
	return 0.0


func figure_scale(_p_cells: Vector2) -> float:
	return 1.0
