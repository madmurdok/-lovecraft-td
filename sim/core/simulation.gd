class_name Simulation
extends RefCounted
## The plain-script game simulation (design note LT-4). Advanced one fixed tick at a
## time by step(); scenes read `state` directly and drain one-shot events.
## Same config + seed + command log -> same events and state (§4).

## LT-82: the constants moved with their code; kept here for existing callers.
const IMMUNITY_KEYS: PackedStringArray = CombatSystem.IMMUNITY_KEYS

var state: SimState
var config: GameConfig
## Read-only view of the one event buffer (LT-80: it lives in SimContext).
var events: Array[SimEvent]:
	get:
		return _ctx.events
## Debug only (LT-12 §1): set by scenes/game.gd in debug builds with `--reveal-fakes`.
## The sim never reads it; only debug_is_fake does, so it cannot change an outcome.
var debug_reveal_fakes := false

var _spawner: SimSpawner
## LT-80 (B5): shared plumbing and the systems split out of this facade; built in _init.
var _ctx: SimContext
var _economy: EconomySystem
var _crew: CrewSystem
var _sanity: SanitySystem
var _light: LightSystem
var _combat: CombatSystem
var _ally: AllySystem
var _spawn: SpawnSystem
var _routes: RouteSystem  ## LT-109: writes state.route_now / route_next
var _barricades: BarricadeSystem  ## LT-176: writes state.barricades / barricade_at
var _flood: FloodSystem  ## LT-179: writes state.flood_*
var _rift: RiftSystem  ## LT-192: writes state.rift_*
var _rooms: RoomSystem  ## LT-220: writes state.rooms
var _traits: TraitSystem
var _hallucinations := HallucinationSystem.new()


func _init(p_config: GameConfig, run_seed: int) -> void:
	_ctx = SimContext.new(p_config, run_seed)
	config = _ctx.config
	state = _ctx.state
	state.map = config.map
	state.lighthouse_hp = config.economy.lighthouse_hp
	# Construction writes start values (gold; sanity, cap, state; oil, beam) but emits and
	# draws nothing, so this order changes no output (LT-80 §3).
	_economy = EconomySystem.new(_ctx)
	_crew = CrewSystem.new(_ctx, _economy)  # LT-32: the reserve (empty when crew is off)
	_sanity = SanitySystem.new(_ctx, _economy)
	# LT-220: built-in rooms into state.rooms; emits, draws and ids nothing. Crew asks it
	# whether a kind can be hired (a method Callable, no reference cycle).
	_rooms = RoomSystem.new(_ctx, _economy, _crew, _sanity)
	_crew.set_room_hooks(_rooms.can_hire_kind)
	_light = LightSystem.new(_ctx, _economy)
	# LT-176: before Routes (its plans read the breach weight); emits, draws and ids nothing.
	_barricades = BarricadeSystem.new(_ctx, _economy)
	_routes = RouteSystem.new(_ctx, _barricades)  # LT-109: the default plan, before any spawn
	# LT-82: Ally holds Combat; Combat spawns through method Callables (object id, no ref).
	# LT-83: Combat holds Spawn (push_back); Spawn compacts allies through a method Callable.
	_spawn = SpawnSystem.new(_ctx)
	_spawn.set_barricades(_barricades)
	_flood = FloodSystem.new(_ctx, _barricades, _spawn)  # LT-179: emits, draws, ids nothing
	_rift = RiftSystem.new(_ctx, _light, _barricades, _spawn)  # LT-192: same
	_combat = CombatSystem.new(_ctx, _light, _sanity, _economy, _spawn)
	_ally = AllySystem.new(_ctx, _combat)
	_combat.set_ally_hooks(_ally.spawn, _ally.allies_of)
	_spawn.set_ally_compact(_ally.compact)
	# LT-106 T5: the enemy traits' one API, after the systems it reaches (method Callables).
	var host := TraitHost.new(_ctx, _spawn.queue_pack_member, _lift_tower)
	_spawn.set_trait_host(host)
	_combat.set_trait_host(host)
	_traits = TraitSystem.new(_ctx, host)


## Without a spawner the run never wins (nothing can be "exhausted"). A WaveDirector
## starts the build phase before wave 1 here (BUILD_STARTED on tick 0).
func set_spawner(s: SimSpawner) -> void:
	_spawner = s
	_spawner.attach(self)


## Inspection only (seed, state); draws go through SimContext.randf / randi_range.
func rng(stream: SimRng.Stream) -> RandomNumberGenerator:
	return _ctx.rng(stream)


## Advances exactly one tick in the fixed order of §3.3. No-op once the outcome is set.
func step() -> void:
	if state.outcome != SimEnums.Outcome.NONE:
		return
	# 1. Tick and per-tick modifiers.
	state.tick += 1
	for e in state.enemies:
		e.reset_modifiers()
	# LT-105 D2: the tower modifier channel starts neutral; slot-2 writers compose into it.
	for t in state.towers:
		t.reset_modifiers()
	# 2. Effect systems: the lighthouse beam first (LT-30: turn, `lit` of towers and enemies),
	# LT-105 D2: tower channel writers in this fixed order, all before apply_auras (the first
	# reader): light (update_beam), LT-106 enemy traits (near_tower, id order, then catalog
	# order; LT-117 lifts move towers here), the LT-117 lift-timer pass (disable). LT-32 posts
	# are channel readers only (their weakness is in their own stats).
	# then Elder Sign auras (LT-11; Corrupted Seal's armor strip, LT-29), the madness buff
	# (LT-23 §3) and the flare's slow; then enemy status timers (LT-29 P6: bleed pulses see
	# this tick's auras and buff; pull immunity counts down) and the LT-106 enemy trait ticks;
	# later slows/stuns add theirs here. The flare timers count down last.
	_light.update_beam()
	_traits.near_tower()
	_combat.apply_auras()
	_sanity.apply_madness_buff()
	_light.apply_flare_slow()
	_combat.tick_statuses()
	_traits.tick_traits()
	# LT-52 (P10): allies past their lifetime are gone; the rest hold their enemy
	# (speed_mult 0, after every other speed modifier).
	_ally.tick_allies()
	_light.count_down_flare()
	# 3. Movement: enemies, then allies chase them (LT-52; contact starts a hold).
	_spawn.move()
	_ally.move_allies()
	# 4. Leaks.
	_spawn.leak()
	# 5. Towers fire / damage: single and line shots (LT-6), AoE casts (LT-11, no sanity
	# cost since LT-23); madness damage and astray shots (LT-13). Kills drop relic tokens
	# (LT-27 §1.3).
	_combat.fire_towers()
	# LT-52 (P10): each holding ally and its enemy trade damage, in ally id order.
	_ally.ally_combat()
	# 5b. Fused charges (LT-47 P2) whose fuse ran out explode, in throw order; a charge
	# thrown this tick waits at least one tick.
	_combat.settle_blasts()
	# 6. Sanity (LT-10): horror drain. Kill regen is paid in slot 5 (CombatSystem._on_enemy_killed),
	# between-waves regen in slot 8 (wave system), each through _add_sanity.
	_sanity.horror_drain()
	# 6b. Relic tokens (LT-27 §1.3): ghosts vanish, real tokens are credited on arrival.
	_economy.settle_tokens()
	# 7. Spawning: queued real pack members due now (LT-63), real town walkers due now
	# (LT-244), then the spawner, then fakes (LT-12) from the spawner's candidates.
	_spawn.release_pack_members(false)
	_spawn.release_town_walkers(false)
	if _spawner != null:
		_spawner.tick(self)
		_hallucinations.tick(self, _spawner, _ctx.sim_rng())
	# 8. Remove dead and leaked enemies and gone allies (LT-52); then the wave system settles
	# a cleared wave (its bonus is paid before the outcome check, so the last wave's bonus
	# lands too).
	_spawn.compact()
	if _spawner != null:
		_spawner.end_tick(self)
	# 8b. Queued fake pack members due now enter after the dawn check (LT-63), so one due on
	# the dawn tick is dropped with the rest instead of entering and dissolving at once.
	# LT-244: fake town walkers likewise.
	_spawn.release_pack_members(true)
	_spawn.release_town_walkers(true)
	# 9. Outcome.
	_check_outcome()


## LT-83: SpawnSystem.spawn_enemy (pack rolls, queue, ids). LT-109: `route_id` "" = the
## default route of the plan in force. LT-244: `walk` = a spawn event that walks through the
## town first (SpawnSystem.spawn_enemy); a direct call enters at once and returns the id.
func spawn_enemy(def_id: String, is_fake := false, route_id := "", walk := false) -> int:
	return _spawn.spawn_enemy(def_id, is_fake, route_id, walk)


## LT-63: true while a real pack member is queued and not entered yet.
func has_queued_real_members() -> bool:
	return _spawn.has_queued_real_members()


func apply_damage(enemy_id: int, amount: float, source: String, ignore_armor := false) -> float:
	return _combat.apply_damage(enemy_id, amount, source, ignore_armor)


## Whether `def_id` may be built on `cell` now; OK or the first failing reason, checked in
## the order of SimCommand.CommandResult, except LT-220's LOCKED (right after UNKNOWN_TOWER)
## and NO_HIRE (right before NOT_ENOUGH_GOLD). Changes nothing.
func can_build(def_id: String, cell: Vector2i) -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not config.towers.has(def_id):
		return SimCommand.CommandResult.UNKNOWN_TOWER
	# LT-220: right after UNKNOWN_TOWER, out of enum order on purpose (a locked tower must not
	# read "not enough gold").
	if _rooms.locked(RoomsConfig.tower_target(def_id)):
		return SimCommand.CommandResult.LOCKED
	var def: TowerDef = config.towers[def_id]
	if not state.map.is_buildable(cell):
		return SimCommand.CommandResult.NOT_BUILDABLE
	if state.tower_at.has(cell):
		return SimCommand.CommandResult.OCCUPIED
	if _crew.no_hire_for_build(def_id):  # LT-220: kind not hireable, reserve short
		return SimCommand.CommandResult.NO_HIRE
	if state.gold < _crew.build_price(def_id):  # LT-32: def.cost with no crew or an empty reserve
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return _ctx.day_only()  # last: keeps "first failing reason in SimCommand.CommandResult order" (LT-27 §3)


## Player command (§1.3, applied at once between ticks): builds an L1 `def_id` on `cell`
## for its cost. On OK the tower gets the next entity id, is ready to fire on the next
## tick, and TOWER_BUILT + GOLD_CHANGED are emitted. Its L1 sanity_reserve then lowers the
## cap (_change_reserve "build", LT-23 §1.2); a cap taken to 0 empties sanity and so starts
## MADNESS. Only gold is checked. Day only (LT-27 §3): refused at night with NOT_BUILD_PHASE.
## LT-32 (crew on, crewed def): the price is build_price (frame + the crew the reserve does
## not cover; def.cost with an empty reserve), `spent` is the frame only (the refund base),
## and the tower takes its crew from the reserve (CREW_CHANGED "build" after GOLD_CHANGED).
func build_tower(def_id: String, cell: Vector2i) -> SimCommand.CommandResult:
	var result := can_build(def_id, cell)
	if result != SimCommand.CommandResult.OK:
		return result
	var def: TowerDef = config.towers[def_id]
	var price := _crew.build_price(def_id)
	var t := SimTower.new()
	t.id = _ctx.next_id()
	t.def = def
	t.cell = cell
	t.pos = state.map.grid.centre(cell)
	t.spent = _crew.frame_price(def_id)
	t.build_tick = state.tick
	t.built_today = true  # LT-169: full refund until dawn
	state.towers.append(t)
	state.tower_at[cell] = t.id
	_ctx.log_command([state.tick, "build", def_id, cell])
	_emit(SimEvent.Type.TOWER_BUILT, t.id, {"def": def_id, "cell": cell, "cost": price})
	_economy.add_gold(-price, "build", t.id)
	_crew.take_for_build(t)
	_sanity.change_reserve(t, _sanity.reserve_of(t), "build")
	return SimCommand.CommandResult.OK


## Whether sell_tower(tower_id) would be applied now; OK or the first failing reason in this
## order: OUTCOME_REACHED, NO_SUCH_TOWER, NOT_A_TOWER (a reserve post, LT-32 Q3),
## NOT_BUILD_PHASE (at night, LT-27 §3). Changes nothing.
func can_sell_tower(tower_id: int) -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	var t := tower_by_id(tower_id)
	if t == null:
		return SimCommand.CommandResult.NO_SUCH_TOWER
	if t.post:
		return SimCommand.CommandResult.NOT_A_TOWER
	return _ctx.day_only()


## Player command: sells tower `tower_id` for economy.sell_refund_ratio of everything spent
## on it, build and upgrades (rounded once, on the total; LT-169: same_day_refund_ratio for a
## tower built this day, see sell_refund) and frees its cell. Emits
## TOWER_SOLD + GOLD_CHANGED, then the cap rises by the tower's reserve (_change_reserve
## "sell", LT-23 Q4); current sanity does not change, in MADNESS too. Day only (LT-27 §3):
## OUTCOME_REACHED, NO_SUCH_TOWER, NOT_A_TOWER, then NOT_BUILD_PHASE at night. LT-32: the
## crew on board returns to the reserve last (CREW_CHANGED "sell"); `spent` holds no crew
## money, so the refund is a share of frame + upgrades.
func sell_tower(tower_id: int) -> SimCommand.CommandResult:
	var result := can_sell_tower(tower_id)
	if result != SimCommand.CommandResult.OK:
		return result
	var t := tower_by_id(tower_id)
	var refund := sell_refund(t)
	var reserve := _sanity.reserve_of(t)
	state.towers.erase(t)
	state.tower_at.erase(t.cell)
	_ally.dismiss_allies(t.id)
	_ctx.log_command([state.tick, "sell", tower_id])
	_emit(SimEvent.Type.TOWER_SOLD, t.id, {"def": t.def.id, "cell": t.cell, "refund": refund})
	_economy.add_gold(refund, "sell", t.id)
	_sanity.change_reserve(t, -reserve, "sell")
	_crew.release(t, "sell")
	return SimCommand.CommandResult.OK


## LT-117: a night-gaunt lift (TraitHost.lift_tower). Moves `t` (same object and id) to
## `to`: cell, pos and tower_at in one place (the one tower_at writer); to == t.cell leaves
## it where it is. Starts its disable timer (`ticks`, TraitSystem.near_tower counts it down)
## and emits TOWER_LIFTED {from, to, by, ticks}. Level, branch, spent, cooldown, targeting
## and the sanity reserve are untouched (the tower still stands).
func _lift_tower(t: SimTower, to: Vector2i, ticks: int, by: int) -> void:
	var from := t.cell
	state.tower_at.erase(from)
	t.cell = to
	t.pos = state.map.grid.centre(to)
	state.tower_at[to] = t.id
	t.lift_ticks_left = ticks
	_emit(SimEvent.Type.TOWER_LIFTED, t.id, {"from": from, "to": to, "by": by, "ticks": ticks})


## Branches upgrade_tower accepts for `t` now (LT-24 §2): [""] at L1, ["a", "b"] at L2,
## [] at L3 and (LT-32) for a reserve post, so upgrade_target never indexes its missing L2.
func upgrade_branches(t: SimTower) -> PackedStringArray:
	if t.post or t.level >= TowerDef.LEVEL_COUNT:
		return PackedStringArray()
	if t.level == TowerDef.LEVEL_COUNT - 1:
		var open := PackedStringArray()  # LT-220: a locked branch is not offered
		for b in TowerDef.BRANCH_IDS:
			if not _rooms.locked(RoomsConfig.branch_target(t.def.id, b)):
				open.append(b)
		return open
	return PackedStringArray([""])


## The level `t` would become with `branch`: def.levels[level + 1] below L2, the branch
## at L2; null at L3 or when `branch` is not one upgrade_branches(t) accepts.
func upgrade_target(t: SimTower, branch := "") -> TowerDef.Level:
	if not upgrade_branches(t).has(branch):
		return null
	if t.level == TowerDef.LEVEL_COUNT - 1:
		return t.def.branches[branch]
	return t.def.levels[t.level + 1]


## LT-85 D7: upgrade_branches for the tower `tower_id` (presentation holds ids, not
## SimTowers); empty when there is no such tower.
func upgrade_branches_of(tower_id: int) -> PackedStringArray:
	var t := tower_by_id(tower_id)
	if t == null:
		return PackedStringArray()
	return upgrade_branches(t)


## LT-85 D7: upgrade_target for the tower `tower_id`; null when there is no such tower.
func upgrade_target_of(tower_id: int, branch := "") -> TowerDef.Level:
	var t := tower_by_id(tower_id)
	if t == null:
		return null
	return upgrade_target(t, branch)


## Whether upgrade_tower(tower_id, branch) would be applied now; OK or the first failing
## reason in this order: OUTCOME_REACHED, NO_SUCH_TOWER, NOT_A_TOWER (LT-32: a post has one
## level and no branches), MAX_LEVEL, NEED_BRANCH, LOCKED (LT-220: a locked L3 branch),
## BAD_BRANCH, NOT_BUILD_PHASE (at night, _day_only), NOT_ENOUGH_GOLD. Only gold is checked,
## not the sanity cap. Changes nothing.
func can_upgrade(tower_id: int, branch := "") -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	var t := tower_by_id(tower_id)
	if t == null:
		return SimCommand.CommandResult.NO_SUCH_TOWER
	if t.post:
		return SimCommand.CommandResult.NOT_A_TOWER
	if t.level >= TowerDef.LEVEL_COUNT:
		return SimCommand.CommandResult.MAX_LEVEL
	if t.level == TowerDef.LEVEL_COUNT - 1 and branch.is_empty():
		return SimCommand.CommandResult.NEED_BRANCH
	# LT-220: before BAD_BRANCH, which a locked branch would otherwise hit (upgrade_branches
	# hides it, so upgrade_target is null).
	if t.level == TowerDef.LEVEL_COUNT - 1 and TowerDef.BRANCH_IDS.has(branch) \
			and _rooms.locked(RoomsConfig.branch_target(t.def.id, branch)):
		return SimCommand.CommandResult.LOCKED
	var target := upgrade_target(t, branch)
	if target == null:
		return SimCommand.CommandResult.BAD_BRANCH
	var day := _ctx.day_only()
	if day != SimCommand.CommandResult.OK:
		return day
	if state.gold < target.upgrade_cost:
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return SimCommand.CommandResult.OK


## Player command (LT-24): raises tower `tower_id` one level (L1 -> L2 with branch "", L2 ->
## L3 with "a"/"b") for the target's upgrade_cost, by day only. The tower keeps its
## id, cell, build_tick, status and running cooldown; the new stats apply from its next
## shot. Emits TOWER_UPGRADED {def, cell, level, branch, cost} + GOLD_CHANGED "upgrade";
## the cap then moves by target reserve - current reserve (_change_reserve "upgrade",
## LT-23 §1.2), like a build: a cap taken to 0 starts MADNESS; a lower reserve raises it.
func upgrade_tower(tower_id: int, branch := "") -> SimCommand.CommandResult:
	var result := can_upgrade(tower_id, branch)
	if result != SimCommand.CommandResult.OK:
		return result
	var t := tower_by_id(tower_id)
	var target := upgrade_target(t, branch)
	var delta := _sanity.reserve_delta(t.def.id, t.stats(), target)
	t.level += 1
	t.branch = branch
	t.spent += target.upgrade_cost
	_ctx.log_command([state.tick, "upgrade", tower_id, branch])
	_emit(SimEvent.Type.TOWER_UPGRADED, t.id, {"def": t.def.id, "cell": t.cell,
		"level": t.level, "branch": branch, "cost": target.upgrade_cost})
	_economy.add_gold(-target.upgrade_cost, "upgrade", t.id)
	_sanity.change_reserve(t, delta, "upgrade")
	return SimCommand.CommandResult.OK


## LT-34 (LT-33 finding 4): whether build_tower(def_id, ...) would start MADNESS: its L1
## sanity_reserve takes the cap to 0 or below (LT-23 Q3); never while already in MADNESS.
## False for an unknown def_id. Checks no gold, cell, phase or outcome: the UI warns only on
## a button can_build allows. Changes nothing.
func would_drive_mad_build(def_id: String) -> bool:
	if not config.towers.has(def_id):
		return false
	var def: TowerDef = config.towers[def_id]
	return _sanity.reserve_drives_mad(def.levels[0].sanity_reserve)


## LT-34: whether upgrade_tower(tower_id, branch) would start MADNESS: its reserve delta
## (reserve_delta, the upgrade's own) takes the cap to 0 or below; never in MADNESS. False
## for an unknown tower or no upgrade_target (L3, a bad branch). Checks no gold, phase or
## outcome. Changes nothing.
func would_drive_mad_upgrade(tower_id: int, branch := "") -> bool:
	var t := tower_by_id(tower_id)
	if t == null:
		return false
	var target := upgrade_target(t, branch)
	if target == null:
		return false
	return _sanity.reserve_drives_mad(_sanity.reserve_delta(t.def.id, t.stats(), target))


## Whether `t` picks a target when it fires (LT-31): its current level acts (deals damage
## or banishes, LT-51 P9). False for an aura tower (Elder Sign), which has no target
## priority to switch, and (LT-52) for a Summoning Circle: it acts, but its units pick the
## nearest enemy themselves, so a priority would change nothing.
func has_targeting(t: SimTower) -> bool:
	var s := t.stats()
	return s.acts() and not s.is_summon()


## LT-85 D7: has_targeting for the tower `tower_id`; false when there is no such tower.
func has_targeting_of(tower_id: int) -> bool:
	var t := tower_by_id(tower_id)
	return t != null and has_targeting(t)


## Whether set_target_priority(tower_id, mode) would be applied now; OK or the first
## failing reason in this order: OUTCOME_REACHED, NO_SUCH_TOWER, NO_TARGETING,
## BAD_PRIORITY. Any phase (it costs nothing). Changes nothing.
func can_set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	var t := tower_by_id(tower_id)
	if t == null:
		return SimCommand.CommandResult.NO_SUCH_TOWER
	if not has_targeting(t):
		return SimCommand.CommandResult.NO_TARGETING
	if not SimTower.TARGET_PRIORITIES.has(mode):
		return SimCommand.CommandResult.BAD_PRIORITY
	return SimCommand.CommandResult.OK


## Player command (LT-31): sets whom tower `tower_id` shoots from its next shot on, in
## any phase, for free. Re-setting the current mode is applied too (logged, event).
## Emits TARGET_PRIORITY_SET {def, cell, mode}; logs [tick, "set_target_priority", id,
## mode]. The tower's cooldown is not touched.
func set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult:
	var result := can_set_target_priority(tower_id, mode)
	if result != SimCommand.CommandResult.OK:
		return result
	var t := tower_by_id(tower_id)
	t.target_priority = mode
	t.locked_id = -1  # LT-50: a beam re-picks by the new mode at its next shot
	_ctx.log_command([state.tick, "set_target_priority", tower_id, mode])
	_emit(SimEvent.Type.TARGET_PRIORITY_SET, t.id, {"def": t.def.id, "cell": t.cell,
		"mode": mode})
	return SimCommand.CommandResult.OK


## Whether call_wave() would be applied now; OK, OUTCOME_REACHED, or NOT_BUILD_PHASE (no
## WaveDirector, or not by day). Changes nothing.
func can_call_wave() -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not (_spawner is WaveDirector) or state.phase != SimEnums.Phase.BUILD:
		return SimCommand.CommandResult.NOT_BUILD_PHASE
	return SimCommand.CommandResult.OK


## Player command ("Light the lamp", LT-27 §1.2): ends the day now; the next wave spawns
## from the next tick on. Sets state.night_luck to early_night_luck() (1 +
## economy.early_night_luck_per_second x whole seconds left on the day timer; LT-221: with
## no day timer, RoomSystem.night_luck(), 1.0 without the Shrine) for this night; pays no
## money. Emits WAVE_STARTED {early: true}.
func call_wave() -> SimCommand.CommandResult:
	var result := can_call_wave()
	if result != SimCommand.CommandResult.OK:
		return result
	var director := _spawner as WaveDirector
	var luck := early_night_luck()
	_ctx.log_command([state.tick, "call_wave"])
	director.start_wave(self, true)
	state.night_luck = luck
	return SimCommand.CommandResult.OK


func buyout_applies() -> bool:
	return _sanity.buyout_applies()


## LT-121: in MADNESS under exit_rule "recover" (SanitySystem.recover_applies).
func recover_applies() -> bool:
	return _sanity.recover_applies()


## LT-120: madness ends under exit_rule "recover", in any state (SanitySystem.recover_rule).
func recover_rule() -> bool:
	return _sanity.recover_rule()


func can_buy_sanity() -> SimCommand.CommandResult:
	return _sanity.can_buy_sanity()


func buy_sanity() -> SimCommand.CommandResult:
	return _sanity.buy_sanity()


func can_debug_set_sanity(value: float) -> SimCommand.CommandResult:
	return _sanity.can_debug_set_sanity(value)


func debug_set_sanity(value: float) -> SimCommand.CommandResult:
	return _sanity.debug_set_sanity(value)


## LT-107: debug_end_night's check, changes nothing: OUTCOME_REACHED once the run is over;
## NOT_NIGHT without a WaveDirector or outside a wave (phase BUILD / DONE); else OK.
func can_debug_end_night() -> SimCommand.CommandResult:
	if state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not (_spawner is WaveDirector) or state.phase != SimEnums.Phase.WAVE:
		return SimCommand.CommandResult.NOT_NIGHT
	return SimCommand.CommandResult.OK


## LT-67 (debug, `--sandbox`): ends the current night now. The WaveDirector marks every
## spawn event of the wave fired (debug_fire_all), the pack queue is emptied, and every live
## real enemy dies with DIED {source: "debug"} (no drop, no sanity regen, no kill reward);
## fakes are left to the dawn. The wave is then cleared by the usual dawn check in slot 8
## of the next tick (wage, sanity regen, BUILD_STARTED or DONE). Logged as
## [tick, "debug_end_night"] so a replay reproduces it. OUTCOME_REACHED once the run is
## over; NOT_NIGHT without a WaveDirector or outside a wave (phase BUILD / DONE); else OK.
func debug_end_night() -> SimCommand.CommandResult:
	var result := can_debug_end_night()
	if result != SimCommand.CommandResult.OK:
		return result
	_ctx.log_command([state.tick, "debug_end_night"])
	(_spawner as WaveDirector).debug_fire_all(self)
	_spawn.clear_pack_queue()
	for e in state.enemies:
		if e.is_live() and not e.is_fake:
			e.dead = true
			_emit(SimEvent.Type.DIED, e.id, {"source": "debug"})
	_spawn.compact()
	return SimCommand.CommandResult.OK


# --- LT-30: lighthouse levels, lamp oil and the flare (player commands) -----------------

func beam_count() -> int:
	return _light.beam_count()


func lighthouse_upgrade_cost() -> int:
	return _light.lighthouse_upgrade_cost()


func can_upgrade_lighthouse() -> SimCommand.CommandResult:
	return _light.can_upgrade_lighthouse()


func upgrade_lighthouse() -> SimCommand.CommandResult:
	return _light.upgrade_lighthouse()


func can_buy_oil() -> SimCommand.CommandResult:
	return _light.can_buy_oil()


func buy_oil() -> SimCommand.CommandResult:
	return _light.buy_oil()


func can_fire_flare() -> SimCommand.CommandResult:
	return _light.can_fire_flare()


func fire_flare() -> SimCommand.CommandResult:
	return _light.fire_flare()


func beam_directions(alpha: float) -> Array[Vector2]:
	return _light.beam_directions(alpha)


## LT-107: runs the command `name` with `args` through its public method (so it is checked
## and logged as a direct call). UNKNOWN_COMMAND (and an error) for a name not in CommandTable.COMMANDS;
## BAD_ARGS (and an error) when args do not match its "args" in count and type; a refused
## call changes nothing.
func issue(name: String, args: Array) -> SimCommand.CommandResult:
	var r := _check(name, args)
	if r != SimCommand.CommandResult.OK:
		push_error("Simulation.issue: %s %s %s" % [SimCommand.CommandResult.find_key(r), name, args])
		return r
	return callv(CommandTable.COMMANDS[name].apply, args)


## LT-107: the command's "can" check for `name` with `args`; changes nothing. Bad input as
## in issue (UNKNOWN_COMMAND / BAD_ARGS and an error).
func can_issue(name: String, args: Array) -> SimCommand.CommandResult:
	var r := _check(name, args)
	if r != SimCommand.CommandResult.OK:
		push_error("Simulation.can_issue: %s %s %s" % [SimCommand.CommandResult.find_key(r), name, args])
		return r
	return callv(CommandTable.COMMANDS[name].can, args)


## LT-34: re-applies one command_log entry [tick, name, args...] now (the caller steps the
## sim to entry[0] first) through the same public command, so it is logged again.
## UNKNOWN_COMMAND (and an error) for an entry naming no command; BAD_ARGS (and an error)
## for a known name whose args do not match CommandTable.COMMANDS in count and type (LT-36). Never
## raises a script error, and a refused entry changes nothing.
func replay_command(entry: Array) -> SimCommand.CommandResult:
	var cmd: Variant = entry[1] if entry.size() > 1 else ""
	var args := entry.slice(2)
	var r := _check(cmd, args)
	if r == SimCommand.CommandResult.UNKNOWN_COMMAND:
		push_error("Simulation.replay_command: unknown entry %s" % [entry])
		return r
	if r == SimCommand.CommandResult.BAD_ARGS:
		push_error("Simulation.replay_command: bad args %s" % [entry])
		return r
	return callv(CommandTable.COMMANDS[String(cmd)].apply, args)


## LT-107: UNKNOWN_COMMAND unless `cmd` is a String/StringName naming a CommandTable.COMMANDS entry;
## BAD_ARGS unless `args` match its "args"; else OK. No side effect, no error.
func _check(cmd: Variant, args: Array) -> SimCommand.CommandResult:
	if typeof(cmd) not in [TYPE_STRING, TYPE_STRING_NAME] or not CommandTable.COMMANDS.has(String(cmd)):
		return SimCommand.CommandResult.UNKNOWN_COMMAND
	if not _args_ok(args, CommandTable.COMMANDS[String(cmd)].args):
		return SimCommand.CommandResult.BAD_ARGS
	return SimCommand.CommandResult.OK


## Whether args has exactly types.size() values, each of the matching type.
func _args_ok(args: Array, types: Array) -> bool:
	if args.size() != types.size():
		return false
	for i in types.size():
		var t := typeof(args[i])
		var want: int = types[i]
		if t == want or (want == TYPE_STRING and t == TYPE_STRING_NAME) \
				or (want == TYPE_FLOAT and t == TYPE_INT):
			continue
		return false
	return true
## LT-81 forwarders: the relic / economy names now live in EconomySystem.
func relic_price(kind: String) -> int:
	return _economy.relic_price(kind)


func relics_value() -> int:
	return _economy.relics_value()


func can_sell_relics(kind := "") -> SimCommand.CommandResult:
	return _economy.can_sell_relics(kind)


func sell_relics(kind := "") -> SimCommand.CommandResult:
	return _economy.sell_relics(kind)


## LT-99 dawn phase hook: the wave director calls it when wave `n` is cleared, before it emits
## WAVE_CLEARED and resets night_luck. The actions run in this order (golden replay pins it);
## a new dawn action is one line here, no director edit. Returns the wave bonus paid.
func on_dawn(n: int) -> int:
	dissolve_fakes("wave_end")  # LT-12 §5: before the bonus, so BUILD starts with none
	settle_all_tokens()  # LT-27 §1.3: dawn credits real tokens, ghosts vanish
	var bonus := award_wave_bonus(n)
	award_wave_sanity()  # LT-10: regen.between_waves, also for the last wave
	auto_restore_sanity()  # LT-13: exit rule auto_restore; regen above is 0 in madness
	_crew.on_dawn()  # LT-32 Q4: posts leave, their men return to the reserve
	_rooms.on_dawn()  # LT-220 (LT-211 §4): arrivals, after the posts' men are back
	_economy.end_same_day_refunds()  # LT-169: towers through the night sell at the sell ratio
	_barricades.on_dawn()  # LT-176: barricades through the night refund at the sell ratio
	_flood.on_dawn()  # LT-179: a flood still up recedes (cut)
	_rift.on_dawn()  # LT-192: rifts still open close (cut)
	return bonus


## LT-109 build-start hook: the wave director calls it first in every build phase (tick 0
## before wave 1, and after each cleared wave that has a next one), before BUILD_STARTED.
## Plans the routes of wave `next_wave` (state.route_next). Draws nothing; on a v2 map emits
## ROUTE_PLANNED (LT-172), on a v1 map nothing.
func on_build_start(next_wave: int) -> void:
	_routes.plan_next(next_wave)
	_flood.plan_preview(next_wave)  # LT-179: the day's flood preview (no event, no draw)
	_rift.plan(next_wave)  # LT-192: draws the sites on RIFT, RIFT_PLANNED (rift waves only)


## LT-109 wave-start hook: the wave director calls it when a wave starts (timer or call_wave),
## after wave_index is advanced and before WAVE_STARTED: the plan made by day becomes the one
## spawns read (state.route_now).
func on_wave_start() -> void:
	_routes.freeze()
	_flood.on_wave_start()  # LT-179: the day's flood preview is the wave's flood (Q4)
	_rift.on_wave_start()  # LT-192: lit sites and counts frozen on the towers standing now


## LT-179: the flood cells in take order (a copy). BUILD: the set wave wave_index + 1 would
## flood with the standing barricades; WAVE: the set frozen at the wave start; empty when
## that wave has no flood, or in NONE / DONE. Pure (no draw, no event).
func flood_preview() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match state.phase:
		SimEnums.Phase.BUILD:
			return _flood.preview_cells()
		SimEnums.Phase.WAVE:
			out.assign(state.flood_cells)
	return out


## LT-247 §2.1: BUILD only (else empty): the next wave's flood cells in take order if one more
## barricade stood on `cell`, under the config's dam_levels (a sea-level flood; a volume flood
## or none answers flood_preview()). A what-if for the bot's dam choice: pure (no state, draw,
## event or command change), `cell` need not be buildable.
func flood_preview_if_barricade(cell: Vector2i) -> Array[Vector2i]:
	if state.phase != SimEnums.Phase.BUILD:
		var none: Array[Vector2i] = []
		return none
	return _flood.preview_if_barricade(cell)


## LT-179: WaveDirector's flood hooks (FloodSystem.step / pending / debug_skip).
func flood_step(wave_tick: int) -> void:
	_flood.step(wave_tick)


func flood_pending() -> bool:
	return _flood.pending()


func flood_debug_skip() -> void:
	_flood.debug_skip()


## LT-192: one {cell: Vector2i, counts: Dictionary (type -> int, spawns order), lit: bool} per
## rift site in site order. BUILD: the next wave's sites, lit by the towers standing now and
## counts halved by it (the freeze's rules: at the last BUILD tick this is what spawns); WAVE:
## the counts frozen at the wave start; empty with no rift, after the close, or in NONE / DONE.
## Pure (no draw, no event). LT-192/S4: a rift wave with 0 sites gives one site-less row
## {route, counts, lit: false} (no "cell"), its creatures' default route (RiftSystem.preview).
func rift_preview() -> Array[Dictionary]:
	if state.phase != SimEnums.Phase.BUILD and state.phase != SimEnums.Phase.WAVE:
		var none: Array[Dictionary] = []
		return none
	return _rift.preview()


## LT-192: WaveDirector's rift hooks (RiftSystem.step / pending / debug_skip).
func rift_step(wave_tick: int) -> void:
	_rift.step(wave_tick)


func rift_pending() -> bool:
	return _rift.pending()


func rift_debug_skip() -> void:
	_rift.debug_skip()


## LT-172 (LT-18 §3): the routes the next wave's groups use (_planned_ids), one
## {"id": String, "cells": Array[Vector2i]} each, in route_ids order, cells start ... L. The
## cells are copies: the plan (state.route_next) stays immutable. ROUTE_PLANNED (v2) tells a
## reader to re-query this.
func planned_routes() -> Array[Dictionary]:
	var plan := state.route_next
	var out: Array[Dictionary] = []
	for id in _planned_ids():
		var cells: Array[Vector2i] = []
		cells.assign(plan.cells.get(id, []))
		out.append({"id": id, "cells": cells})
	return out


## LT-204 §1.3: the routes wave `state.route_next.wave + ahead` would use, one
## {"id": String, "cells": Array[Vector2i]} each, in route_ids order (RouteSystem.group_routes
## and used_ids, the rule plan_next and planned_routes share), cells copied from
## state.route_next.cells (today's field and barricade weight). Empty when that wave is < 1 or
## past waves.json. upcoming_routes(0) == planned_routes(). Pure: no draw, no event, no write.
func upcoming_routes(ahead: int) -> Array[Dictionary]:
	var plan := state.route_next
	var wave := plan.wave + ahead
	var out: Array[Dictionary] = []
	if config.waves == null or wave < 1 or wave > config.waves.waves.size():
		return out
	var probe := RoutePlan.new()
	probe.group_routes = RouteSystem.group_routes(config, wave)
	for id in RouteSystem.used_ids(probe, config.map.route_ids):
		var cells: Array[Vector2i] = []
		cells.assign(plan.cells.get(id, []))
		out.append({"id": id, "cells": cells})
	return out


## LT-109 §2.8 (bot scoring): the cells of every route the next wave's groups use
## (_planned_ids), each cell once, in route_ids order, then walking order. On a v1 map:
## map.path.
func planned_route_cells() -> Array[Vector2i]:
	var plan := state.route_next
	var seen := {}
	var out: Array[Vector2i] = []
	for id in _planned_ids():
		for c: Vector2i in plan.cells.get(id, []):
			if not seen.has(c):
				seen[c] = true
				out.append(c)
	return out


## The route ids of state.route_next's groups (the default route_ids[0] when it names none),
## in route_ids order; the rule RouteSystem.used_ids shares with ROUTE_PLANNED.
func _planned_ids() -> PackedStringArray:
	return RouteSystem.used_ids(state.route_next, config.map.route_ids)


# --- LT-32: crew (CrewSystem forwarders) ------------------------------------------------

func crew_need(def_id: String) -> int:
	return _crew.crew_need(def_id)


func build_price(def_id: String) -> int:
	return _crew.build_price(def_id)


## LT-118: the frame part of a crewed def's price (def.cost when uncrewed or crew is off).
func frame_price(def_id: String) -> int:
	return _crew.frame_price(def_id)


func can_hire(kind: String) -> SimCommand.CommandResult:
	return _crew.can_hire(kind)


func hire(kind: String) -> SimCommand.CommandResult:
	return _crew.hire(kind)


func can_deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _crew.can_deploy(kind, cell)


func deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _crew.deploy(kind, cell)


func crew_reserve() -> Dictionary:
	return _crew.reserve()


func post_def(kind: String) -> TowerDef:
	return _crew.post_def(kind)


# --- LT-220: rooms (RoomSystem forwarders) --------------------------------------------------

func rooms_on() -> bool:
	return _rooms.rooms_on()


## Whether an `opens` target ("tower:<id>" / "branch:<tower>.<a|b>") is locked now.
func room_locked(target: String) -> bool:
	return _rooms.locked(target)


## LT-290: `slot` a rooms.json slot id, "" = the first free one (RoomSystem.auto_slot).
func can_build_room(id: String, slot := "") -> SimCommand.CommandResult:
	return _rooms.can_build_room(id, slot)


func build_room(id: String, slot := "") -> SimCommand.CommandResult:
	return _rooms.build_room(id, slot)


## The slot id built room `id` stands in, "" when not built (LT-290).
func room_slot(id: String) -> String:
	return _rooms.room_slot(id)


## LT-290: the slot build_room(id, "") would take now, "" when none.
func auto_slot(id: String) -> String:
	return _rooms.auto_slot(id)


## LT-290: the open slot ids now, rooms.json order.
func slots_open() -> PackedStringArray:
	return _rooms.slots_open()


func rooms_built() -> Dictionary:
	return _rooms.rooms_built()


func can_hire_kind(kind: String) -> bool:
	return _rooms.can_hire_kind(kind)


func would_drive_mad_room(id: String) -> bool:
	return _rooms.would_drive_mad_room(id)


## LT-223: same-day room sale (RoomSystem.can_sell_room / sell_room).
func can_sell_room(id: String) -> SimCommand.CommandResult:
	return _rooms.can_sell_room(id)


func sell_room(id: String) -> SimCommand.CommandResult:
	return _rooms.sell_room(id)


## Display names of what selling room `id` would strand (rooms needing it, towers it opens).
func room_users(id: String) -> PackedStringArray:
	return _rooms.room_users(id)


func rooms_today() -> PackedStringArray:
	return _rooms.rooms_today()


# --- LT-176: barricades (BarricadeSystem forwarders) --------------------------------------
# Every OK build / repair / remove re-plans the next wave's routes (LT-18 §3.1 a); all three
# are day only, so the frozen route_now never changes at night.

func barricades_on() -> bool:
	return _barricades.barricades_on()


func barricade_cost() -> int:
	return _barricades.cost()


func barricade_cap() -> int:
	return _barricades.cap()


## Pro rata repair price of barricade `id`; 0 when there is no such barricade.
func repair_cost_of(id: int) -> int:
	var b := _barricades.barricade_by_id(id)
	return 0 if b == null else _barricades.repair_cost(b)


## Remove refund of barricade `id`; 0 when there is no such barricade.
func remove_refund_of(id: int) -> int:
	var b := _barricades.barricade_by_id(id)
	return 0 if b == null else _barricades.remove_refund(b)


func can_build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	return _barricades.can_build_barricade(cell)


func build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	return _replan_after(_barricades.build_barricade(cell))


func can_repair_barricade(id: int) -> SimCommand.CommandResult:
	return _barricades.can_repair_barricade(id)


func repair_barricade(id: int) -> SimCommand.CommandResult:
	return _replan_after(_barricades.repair_barricade(id))


func can_remove_barricade(id: int) -> SimCommand.CommandResult:
	return _barricades.can_remove_barricade(id)


func remove_barricade(id: int) -> SimCommand.CommandResult:
	return _replan_after(_barricades.remove_barricade(id))


## After an OK barricade command: plan wave wave_index + 1 again (in BUILD the wave the build
## start planned), so route_next reads the new breach weight. Returns `result`.
func _replan_after(result: SimCommand.CommandResult) -> SimCommand.CommandResult:
	if result == SimCommand.CommandResult.OK:
		_routes.plan_next(state.wave_index + 1)
		_flood.plan_preview(state.wave_index + 1)  # LT-179: the water weight changed too
	return result


## 1.0 without a WaveDirector (the director is the facade's, so it is passed in). LT-221:
## with no day timer, the rooms' night luck (RoomSystem.night_luck).
func early_night_luck() -> float:
	var director := _spawner as WaveDirector
	return _economy.early_night_luck(director != null,
		director != null and director.has_timer(), _rooms.night_luck())


func sell_refund(t: SimTower) -> int:
	return _economy.sell_refund(t)


## LT-85 D7: sell_refund for the tower `tower_id`; 0 when there is no such tower.
func sell_refund_of(tower_id: int) -> int:
	var t := tower_by_id(tower_id)
	if t == null:
		return 0
	return sell_refund(t)


func award_wave_bonus(wave_number: int) -> int:
	return _economy.award_wave_bonus(wave_number)


func settle_all_tokens() -> void:
	_economy.settle_all_tokens()


## Test-only forwarder (LT-81, like LT-80 Q1: relic_ui / ui_event_refresh tests stock relics).
func _add_relics(kind: String, delta: int, reason: String, token: int) -> void:
	_economy.add_relics(kind, delta, reason, token)


func auto_restore_sanity() -> float:
	return _sanity.auto_restore_sanity()


func restore_target() -> float:
	return _sanity.restore_target()


func reserve_of(t: SimTower) -> float:
	return _sanity.reserve_of(t)


func reserve_delta(def_id: String, from: TowerDef.Level, to: TowerDef.Level) -> float:
	return _sanity.reserve_delta(def_id, from, to)


func award_wave_sanity() -> float:
	return _sanity.award_wave_sanity()


func sanity_state_for(s: float) -> SimEnums.SanityState:
	return _sanity.sanity_state_for(s)


## LT-121: sanity at which MADNESS ends under exit_rule "recover" (SanitySystem.exit_target).
func exit_target() -> float:
	return _sanity.exit_target()


## LT-76 (LT-65 §3.2), LT-105 D7 read-only: the modifier channel of tower `tower_id` as the
## sim fires with it (SimTower.modifiers: {power_mult, interval_mult, miss_add, ignore_miss,
## disabled}; the last tick's values between ticks); {} for no such tower.
func tower_mults(tower_id: int) -> Dictionary:
	var t := tower_by_id(tower_id)
	if t == null:
		return {}
	return t.modifiers()


## LT-76 (LT-65 §3.2): the tower standing on `cell` (built or building), or null.
func tower_at_cell(cell: Vector2i) -> SimTower:
	if not state.tower_at.has(cell):
		return null
	return tower_by_id(state.tower_at[cell])


func tower_by_id(id: int) -> SimTower:
	return _combat.tower_by_id(id)


func enemies_in_range(cell: Vector2i, range_cells: float) -> Array[SimEnemy]:
	return _combat.enemies_in_range(cell, range_cells)


func enemies_near(centre: Vector2, radius: float) -> Array[SimEnemy]:
	return _combat.enemies_near(centre, radius)


func enemy_by_id(id: int) -> SimEnemy:
	return _combat.enemy_by_id(id)


## Position in cell units, interpolated between the last two ticks by `alpha` (0..1).
func enemy_position(e: SimEnemy, alpha: float) -> Vector2:
	var d := roundi(lerpf(float(e.prev_distance), float(e.distance), alpha))
	return e.route.position_at(d)


## LT-85 (D1-D3, §3-§4): a fresh read-only copy of what presentation reads: live enemies,
## towers and live allies as records (id order) plus the SimState scalars. Pure: no RNG
## draw, no state write, no event, and no cache (the caller, Game, keeps one per changed
## frame). EnemyRecord.madness_buffed copies what slot 2 applied this tick (SimEnemy.madness_buffed),
## not the sanity state at build time, which can move later in the tick or between ticks.
## `prev`, an earlier snapshot of this sim (Game passes its current one), only saves work:
## a TowerRecord of it that still copies its tower is shared, not rebuilt (LT-85/S15). The
## result equals snapshot() field for field either way. LT-147: `movers` false leaves
## `enemies` and `allies` empty (a tool's per-tick read of towers and scalars; SimDriver).
func snapshot(prev: SimSnapshot = null, movers := true) -> SimSnapshot:
	var snap := SimSnapshot.new()
	var last_id := -1
	var in_order := true
	if movers:
		for e in state.enemies:
			if e.is_live():
				if e.id <= last_id:
					in_order = false
				last_id = e.id
				snap.enemies.append(EnemyRecord.new(e))
	for t in state.towers:
		var r: TowerRecord = prev.tower(t.id) if prev != null else null
		snap.towers.append(r if r != null and r.copies(t) else TowerRecord.from_tower(t))
	if movers:
		for a in state.allies:
			if a.is_live():
				snap.allies.append(AllyRecord.new(a))
		_add_town_walkers(snap)
	snap.tick = state.tick
	snap.outcome = state.outcome
	snap.phase = state.phase
	snap.wave_index = state.wave_index
	snap.waves_total = state.waves_total
	snap.build_ticks_left = state.build_ticks_left
	snap.gold = state.gold
	snap.relics = state.relics.duplicate()
	snap.sanity = state.sanity
	snap.sanity_cap = state.sanity_cap
	snap.sanity_state = state.sanity_state
	snap.lighthouse_hp = state.lighthouse_hp
	snap.lighthouse_level = state.lighthouse_level
	snap.night_luck = state.night_luck
	snap.oil = state.oil
	snap.flare_ticks_left = state.flare_ticks_left
	snap.flare_cooldown_ticks = state.flare_cooldown_ticks
	snap.map = state.map
	for b in state.barricades:
		snap.add_barricade(b, state.map.grid.centre(b.cell))
	snap.barricade_cap = _barricades.cap()
	snap.rooms = state.rooms.duplicate()  # LT-220
	snap.slots_open = _rooms.slots_open()  # LT-290
	if state.phase == SimEnums.Phase.BUILD:
		snap.flood_forecast = flood_preview()
	snap.flood_cells = state.flood_cells
	snap.flood_bands = state.flood_bands
	snap.flood_phase = state.flood_phase
	snap.flood_progress = _flood_progress()
	match state.phase:  # LT-233: the sea level shown (forecast by day, the wave's by night)
		SimEnums.Phase.BUILD:
			snap.flood_level = _flood.shown_level(true)
		SimEnums.Phase.WAVE:
			snap.flood_level = _flood.shown_level(false)
	snap.rifts = rift_preview()
	snap.rift_phase = state.rift_phase
	snap.rift_progress = _rift_progress()
	snap.index(state.tower_at, in_order)
	return snap


## LT-244: one TownWalkerRecord per queued town walker (SpawnSystem.town_walkers), queue order;
## each route's street (TownRules.street_points with the walk's cells) is built once per call.
func _add_town_walkers(snap: SimSnapshot) -> void:
	var queued := _spawn.town_walkers()
	if queued.is_empty():
		return
	var cells := TownRules.walk_cells(config)
	var streets: Dictionary[String, PackedVector2Array] = {}
	for q: Array in queued:
		var id: String = q[4]
		if not streets.has(id):
			streets[id] = TownRules.street_points(state.map, id, cells)
		snap.add_town_walker(q[1], id, q[5], q[0], streets[id])


## LT-179: how far the flood is up, 0..1: RISING elapsed / ticks, FALLING 1 - elapsed / ticks
## (1.0 while ticks is 0); 0 in NONE / PENDING.
func _flood_progress() -> float:
	var ticks := state.flood_phase_ticks
	var elapsed := float(state.tick - state.flood_phase_tick)
	match state.flood_phase:
		SimEnums.FloodPhase.RISING:
			return 1.0 if ticks == 0 else clampf(elapsed / ticks, 0.0, 1.0)
		SimEnums.FloodPhase.FALLING:
			return 1.0 if ticks == 0 else clampf(1.0 - elapsed / ticks, 0.0, 1.0)
	return 0.0


## LT-192: how far the open rifts are through their window, 0..1: OPEN elapsed / ticks (1.0
## while ticks is 0); 0 otherwise.
func _rift_progress() -> float:
	if state.rift_phase != SimEnums.RiftPhase.OPEN:
		return 0.0
	var ticks := state.rift_phase_ticks
	if ticks == 0:
		return 1.0
	return clampf(float(state.tick - state.rift_phase_tick) / ticks, 0.0, 1.0)


func spawn_ally(tower: int, source: String, at: Vector2, hp: float, dps: float, speed: float,
		flying: bool, lifetime_ticks: int, leash: float, contact: float) -> int:
	return _ally.spawn(tower, source, at, hp, dps, speed, flying, lifetime_ticks, leash, contact)


func ally_by_id(id: int) -> SimAlly:
	return _ally.ally_by_id(id)


func allies_of(tower_id: int) -> Array[SimAlly]:
	return _ally.allies_of(tower_id)


func ally_position(a: SimAlly, alpha: float) -> Vector2:
	return _ally.ally_position(a, alpha)


## Every event since the last drain, oldest first; clears the buffer.
func drain_events() -> Array[SimEvent]:
	var out := _ctx.events
	_ctx.events = []
	return out


## For sim systems outside this script (the wave director); scenes never call it.
func emit_event(type: SimEvent.Type, id: int, data: Dictionary) -> void:
	_emit(type, id, data)


func _emit(type: SimEvent.Type, id: int, data: Dictionary) -> void:
	# Inlined rather than _ctx.emit: the hottest call in the sim (LT-80 §2).
	_ctx.events.append(SimEvent.new(type, state.tick, id, data))


## Test-only forwarder (LT-80, like Q1: ui_event_refresh / scene_game tests top up gold).
func _add_gold(delta: int, reason: String, id: int) -> void:
	_economy.add_gold(delta, reason, id)


## Test-only forwarder (LT-80 Q1; B8 revisits it).
func _add_sanity(delta: float, reason: String, id: int) -> float:
	return _sanity.add(delta, reason, id)


# --- LT-30: the lighthouse beam in the sim (LT-26 §1.1; trig-free: + - * / sqrt only) ----

func flare_seconds() -> float:
	return _light.flare_seconds()


func flare_burn() -> Dictionary:
	return _light.flare_burn()


func oil_cap() -> int:
	return _light.oil_cap()


func flare_cost_oil() -> int:
	return _light.flare_cost_oil()


func oil_for_flare() -> int:
	return _light.oil_for_flare()


func light_at(p: Vector2, skip_id := -1) -> Dictionary:
	return _light.light_at(p, skip_id)


## LT-147: LightRules.covers on this sim's grid (a caster of `range_cells` on `cell` covers
## `p`), for SimDriver: sim/view may not name sim/rules.
func light_covers(cell: Vector2i, range_cells: float, p: Vector2) -> bool:
	return LightRules.covers(config.map.grid, cell, range_cells, p)


## LT-236: tool queries on a map with no running sim (SimDriver forwards them): the flood floor
## default and the barricade-free sea-level floods, from FloodSystem.
static func default_floor_cells() -> int:
	return FloodSystem.default_floor_cells()


static func sea_level_floods(map: MapDef, floor_cells: int) -> Array[Array]:
	return FloodSystem.sea_level_floods(map, floor_cells)


## LT-70 §2.1: the aura / cast radius test; the rule is LightRules.in_cast_radius (kept here
## for existing callers).
static func in_cast_radius(c: Vector2, range_cells: float, p: Vector2) -> bool:
	return LightRules.in_cast_radius(c, range_cells, p)


## Test-only forwarder (LT-80 Q1; B8 revisits it).
func _is_lit(px: float, py: float) -> bool:
	return _light.is_lit(px, py)


## Test-only forwarder (LT-80, like Q1: madness_buff_test reads it; B8 revisits it).
func _madness_buff_blocked(e: SimEnemy) -> bool:
	return _sanity.madness_buff_blocked(e)


## Test-only forwarders (LT-82, like LT-80 Q1: dynamite / branch_effects tests).
func _push_back(e: SimEnemy, cells: float) -> void:
	_spawn.push_back(e, cells)


func _apply_bleed(e: SimEnemy, dps: float, seconds: float, source: String) -> void:
	_combat.apply_bleed(e, dps, seconds, source)


## LT-12 §5 (called by the wave director when a wave is cleared): SpawnSystem.dissolve_fakes.
func dissolve_fakes(reason: String) -> void:
	_spawn.dissolve_fakes(reason)


## The only way a scene may tell a fake (LT-12 §1): false unless debug_reveal_fakes.
func debug_is_fake(e: SimEnemy) -> bool:
	return debug_reveal_fakes and e.is_fake


## LT-85 D6: debug_is_fake by id (records have no fake field): false unless
## debug_reveal_fakes, and false for an id that is not an enemy.
func debug_is_fake_id(id: int) -> bool:
	if not debug_reveal_fakes:
		return false
	var e := enemy_by_id(id)
	return e != null and e.is_fake


func live_fakes_in_range(cell: Vector2i, range_cells: float) -> Array[SimEnemy]:
	return _combat.live_fakes_in_range(cell, range_cells)


func threshold() -> SanityConfig.Threshold:
	return _sanity.threshold()


## Lose first, so a leak that empties HP on the last enemy is a loss (§5).
func _check_outcome() -> void:
	if state.lighthouse_hp == 0:
		state.outcome = SimEnums.Outcome.LOST
		_emit(SimEvent.Type.OUTCOME, 0, {"result": "lost"})
		return
	if _spawner == null or not _spawner.is_exhausted() or _spawn.has_queued_real_members():
		return
	for e in state.enemies:
		if not e.is_fake:
			return
	state.outcome = SimEnums.Outcome.WON
	_emit(SimEvent.Type.OUTCOME, 0, {"result": "won"})
