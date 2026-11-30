class_name SimReader
extends RefCounted
## LT-136 (§2.2): the read-only query object ui/ holds on a running Simulation (owner: "a read
## object in sim/view"). Each member forwards to the same-named Simulation query with the same
## signature and defaults; nothing here writes the sim: no issue, no step, no drain_events, no
## snapshot (the Game keeps its own cadence), no accessor that hands out the Simulation, its
## state or a Sim* entity. Answers are values, copies or the shared immutable config defs.
## Not stateful, unlike SimDriver (which caches snapshots and drives a run for tools); LT-138
## decides whether the two merge. The method list is pinned by a test: a new member is a new
## forward of an existing query, never a writer.

## The shared immutable config the sim was built with (read-only).
var config: GameConfig:
	get:
		return _sim.config

var _sim: Simulation


func _init(sim: Simulation) -> void:
	_sim = sim


# Sanity (LT-13/14, LT-121)
func exit_target() -> float:
	return _sim.exit_target()


func recover_applies() -> bool:
	return _sim.recover_applies()


func recover_rule() -> bool:
	return _sim.recover_rule()


func buyout_applies() -> bool:
	return _sim.buyout_applies()


func can_buy_sanity() -> SimCommand.CommandResult:
	return _sim.can_buy_sanity()


# Day
func can_call_wave() -> SimCommand.CommandResult:
	return _sim.can_call_wave()


func early_night_luck() -> float:
	return _sim.early_night_luck()


# Relics (LT-27)
func relics_value() -> int:
	return _sim.relics_value()


func relic_price(kind: String) -> int:
	return _sim.relic_price(kind)


func can_sell_relics(kind := "") -> SimCommand.CommandResult:
	return _sim.can_sell_relics(kind)


# Lighthouse, oil and flare (LT-30)
func beam_count() -> int:
	return _sim.beam_count()


func lighthouse_upgrade_cost() -> int:
	return _sim.lighthouse_upgrade_cost()


func can_upgrade_lighthouse() -> SimCommand.CommandResult:
	return _sim.can_upgrade_lighthouse()


func oil_cap() -> int:
	return _sim.oil_cap()


func flare_cost_oil() -> int:
	return _sim.flare_cost_oil()


func oil_for_flare() -> int:
	return _sim.oil_for_flare()


func flare_seconds() -> float:
	return _sim.flare_seconds()


func can_buy_oil() -> SimCommand.CommandResult:
	return _sim.can_buy_oil()


func can_fire_flare() -> SimCommand.CommandResult:
	return _sim.can_fire_flare()


# Crew (LT-32)
func crew_reserve() -> Dictionary:
	return _sim.crew_reserve()


func crew_need(def_id: String) -> int:
	return _sim.crew_need(def_id)


func frame_price(def_id: String) -> int:
	return _sim.frame_price(def_id)


func can_hire(kind: String) -> SimCommand.CommandResult:
	return _sim.can_hire(kind)


func can_deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _sim.can_deploy(kind, cell)


func post_def(kind: String) -> TowerDef:
	return _sim.post_def(kind)


# Build
func can_build(def_id: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _sim.can_build(def_id, cell)


func build_price(def_id: String) -> int:
	return _sim.build_price(def_id)


func would_drive_mad_build(def_id: String) -> bool:
	return _sim.would_drive_mad_build(def_id)


# Tower: upgrade, sell, targeting
func upgrade_branches_of(tower_id: int) -> PackedStringArray:
	return _sim.upgrade_branches_of(tower_id)


func upgrade_target_of(tower_id: int, branch := "") -> TowerDef.Level:
	return _sim.upgrade_target_of(tower_id, branch)


func can_upgrade(tower_id: int, branch := "") -> SimCommand.CommandResult:
	return _sim.can_upgrade(tower_id, branch)


func would_drive_mad_upgrade(tower_id: int, branch := "") -> bool:
	return _sim.would_drive_mad_upgrade(tower_id, branch)


func can_sell_tower(tower_id: int) -> SimCommand.CommandResult:
	return _sim.can_sell_tower(tower_id)


func sell_refund_of(tower_id: int) -> int:
	return _sim.sell_refund_of(tower_id)


func tower_mults(tower_id: int) -> Dictionary:
	return _sim.tower_mults(tower_id)


func has_targeting_of(tower_id: int) -> bool:
	return _sim.has_targeting_of(tower_id)


func can_set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult:
	return _sim.can_set_target_priority(tower_id, mode)
