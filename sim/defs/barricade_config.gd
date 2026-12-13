class_name BarricadeConfig
extends RefCounted
## LT-176 (LT-18 §3, §13 Q4): data/barricades.json, the optional barricade block. A barricade
## stands on a channel cell, adds breach weight to the route field (by day) and stops ground
## walkers until they break it (at night). Absent file -> GameConfig.barricades is null
## (barricades off); `enabled: false` -> parsed and validated, but GameConfig.barricades_on()
## is false. Every field is optional; an absent one takes the default below.

const FIELDS := ["enabled", "cost", "hp", "weight_cells", "water_weight_cells", "max_count",
	"per_lighthouse_level", "floor_cells", "dam_levels", "breach"]
## The `breach` key for every enemy id not listed in it.
const BREACH_DEFAULT_KEY := "default"
## LT-233 (LT-210 §4.1, owner D5): a barricade is a dam one step high (FloodRules.DAM_LEVELS).
const DEFAULT_DAM_LEVELS := 1

var enabled := true
var cost := 40  ## build price, >= 0
var hp := 100.0  ## max HP of a fresh barricade, > 0
var weight_cells := 8  ## route weight of a fresh barricade, in cells (LT-18 §3), >= 0
var water_weight_cells := 4  ## flood weight of a fresh barricade, in cells (LT-179), >= 0
var max_count := 3  ## live barricades allowed at lighthouse level L1, >= 0
var per_lighthouse_level := 1  ## added per lighthouse level above L1, >= 0
var floor_cells := 6  ## no barricade on a cell with base route cost < this many cells, >= 0
## LT-245: sea levels a standing barricade adds to its cell's height in a level flood, >= 0;
## 0 = barricades raise no dam (the lab's dam-off arm, LT-210 §8 A6).
var dam_levels := DEFAULT_DAM_LEVELS
## Enemy id -> breach factor (breach DPS = leak_damage x factor), >= 0; file order.
var breach: Dictionary[String, float] = {"hybrid": 2.0, "shoggoth": 4.0}
var breach_default := 1.0  ## the factor of an enemy id not in `breach`


## `enemy_ids`: every id of enemies.json (GameConfig ctx); a `breach` key other than
## "default" must be one of them. Empty (enemies.json unreadable) skips that check.
static func parse(r: ConfigReader, root: Dictionary, enemy_ids: Array) -> BarricadeConfig:
	r.check_keys(root, FIELDS, "")
	var c := BarricadeConfig.new()
	c.enabled = r.opt_bool(root, "enabled", "", c.enabled)
	c.cost = _opt_int(r, root, "cost", c.cost)
	c.hp = r.opt_number(root, "hp", "", c.hp, 0.0, INF, true)
	c.weight_cells = _opt_int(r, root, "weight_cells", c.weight_cells)
	c.water_weight_cells = _opt_int(r, root, "water_weight_cells", c.water_weight_cells)
	c.max_count = _opt_int(r, root, "max_count", c.max_count)
	c.per_lighthouse_level = _opt_int(r, root, "per_lighthouse_level", c.per_lighthouse_level)
	c.floor_cells = _opt_int(r, root, "floor_cells", c.floor_cells)
	c.dam_levels = _opt_int(r, root, "dam_levels", c.dam_levels)
	if root.has("breach"):
		var bo: Variant = r.as_object(root["breach"], "breach")
		if bo != null:
			c.breach.clear()
			for key: Variant in bo:
				var id := str(key)
				var path := ConfigReader.join("breach", id)
				var f := r.as_number(bo[key], path, 0.0, INF, false, 0.0)
				if id == BREACH_DEFAULT_KEY:
					c.breach_default = f
				elif not enemy_ids.is_empty() and not enemy_ids.has(id):
					r.error(path, "unknown enemy \"%s\"" % id)
				else:
					c.breach[id] = f
	return c


## An optional whole number >= 0; `default` when absent.
static func _opt_int(r: ConfigReader, o: Dictionary, key: String, default: int) -> int:
	if not o.has(key):
		return default
	return r.as_int(o[key], ConfigReader.join("", key), 0, INF, default)


## Breach DPS of one enemy of `def` against a barricade: leak_damage x its factor
## (`breach[def.id]`, else `breach_default`).
func breach_dps(def: EnemyDef) -> float:
	return def.leak_damage * float(breach.get(def.id, breach_default))
