class_name FxRenderer
extends RefCounted
## LT-137 §2.2: the base of a per-kind fx renderer under scenes/board/fx/. FxRegistry holds
## one instance per kind; FxLayer's two draw passes look the kind up there and call `draw`.
## Stateless: one shared instance per kind serves every FxLayer (tests make many).

var upright := false  ## drawn in FxLayer._draw_effects (gci null)
var ground := false  ## drawn in FxLayer.draw_ground (on gci)
var fallback_color := Color.BLACK  ## for an fx dict without "color" (hand-built in tests)
var fallback_accent := Color.BLACK  ## LT-137 §3.1: the same for "accent" (kinds with one)


## Draws `fx` on `layer` (upright pass, gci null) or on `gci` (ground pass).
func draw(_layer: FxLayer, _fx: Dictionary, _gci: CanvasItem) -> void:
	pass


# SHOT kinds only (C4): the builder half, called from FxLayer._shot_fx / on_event.

## The effect dict of one SHOT: FxLayer's generic dict (with the astray substitution), shaped
## by `shape` unless the shot went astray.
func shot_fx(layer: FxLayer, t: TowerRecord, data: Dictionary, look: String,
		row: Dictionary) -> Dictionary:
	return layer.base_shot_fx(t, data, look, row, self)


## The kind's own fields of a non-astray shot: ttl, end, radius, pass_t, factor, ...
func shape(_layer: FxLayer, _fx: Dictionary, _t: TowerRecord, _data: Dictionary) -> void:
	pass


## The ring of an empty astray shot of this kind (cells); < 0: the plain astray ring.
func fizzle_radius() -> float:
	return -1.0


## Called once the SHOT's effect is built, before it is added (sim-time fields, replacing).
func on_shot(_layer: FxLayer, _fx: Dictionary, _tick: int, _t: TowerRecord) -> void:
	pass


## The live effects per tower for this kind (the look row's cap by default).
func cap(_t: TowerRecord, row_cap: int) -> int:
	return row_cap
