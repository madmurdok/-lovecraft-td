class_name FxRegistry
extends RefCounted
## LT-137 §2.3: the fx renderers by kind (the `kind` an fx dict carries, the `fx` field of a
## look row). Built once, on first use, and shared by every FxLayer; the per-pass maps hold
## only the kinds with that half, so a pass makes one lookup per effect. Static, never
## instanced. An explicit list (no directory scan: an exported build holds no .gd names).

static var _all: Dictionary[String, FxRenderer] = {}
static var _up: Dictionary[String, FxRenderer] = {}
static var _ground: Dictionary[String, FxRenderer] = {}


## Every renderer by kind.
static func all() -> Dictionary[String, FxRenderer]:
	if _all.is_empty():
		_all = {
			"tracer": FxTracer.new(), "harpoon": FxHarpoon.new(), "astray": FxAstray.new(),
			"dynamite": FxDynamite.new(), "shell": FxShell.new(), "lift": FxLift.new(),
			"wave": FxWave.new(), "beam": FxBeam.new(), "banish": FxBanish.new(),
			"blast": FxBlast.new(), "death": FxDeath.new(), "dissolve": FxDissolve.new(),
			"leak": FxLeak.new(),
		}
		var rows := LookCatalog.builtin()
		for k: String in _all:
			var r: FxRenderer = _all[k]
			# The fallback colour and accent are the built-in look row of the same id (blast:
			# dynamite's).
			var row: Dictionary = rows.get("dynamite" if k == "blast" else k, {})
			if row.has("color"):
				r.fallback_color = row["color"]
			if row.has("accent"):
				r.fallback_accent = row["accent"]
			if r.upright:
				_up[k] = r
			if r.ground:
				_ground[k] = r
	return _all


## The renderers drawn in the upright pass (FxLayer._draw_effects).
static func upright() -> Dictionary[String, FxRenderer]:
	all()
	return _up


## The renderers drawn in the ground pass (FxLayer.draw_ground).
static func ground() -> Dictionary[String, FxRenderer]:
	all()
	return _ground
