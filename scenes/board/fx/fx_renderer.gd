class_name FxRenderer
extends RefCounted
## LT-137 §2.2: the base of a per-kind fx renderer under scenes/board/fx/. FxRegistry holds
## one instance per kind; FxLayer's two draw passes look the kind up there and call `draw`.
## Stateless: one shared instance per kind serves every FxLayer (tests make many).

var upright := false  ## drawn in FxLayer._draw_effects (gci null)
var ground := false  ## drawn in FxLayer.draw_ground (on gci)
var fallback_color := Color.BLACK  ## for an fx dict without "color" (hand-built in tests)


## Draws `fx` on `layer` (upright pass, gci null) or on `gci` (ground pass).
func draw(_layer: FxLayer, _fx: Dictionary, _gci: CanvasItem) -> void:
	pass
