extends RefCounted
## Bot decision policies (LT-15 .. LT-70; split out of tools/bot_runs.gd by LT-86): what each
## strategy builds, buys and fires, by day and by night. LT-101: the strategies (build orders,
## L3 branch picks, cap floors, flags) and the shared tunables are data in
## tools/bot/strategies.json, loaded by tools/bot/strategy_table.gd; this file interprets
## them and keeps the policies with real control flow (cap guard, blocked-item handling,
## upgrade pick, lighthouse, oil, flare). One instance serves one harness: it owns the
## per-run counters and is configured by the harness through the fields below. LT-147: it
## holds the sim as a SimDriver (reads from its snapshot, commands through issue()).

const Placement := preload("res://tools/bot/bot_placement.gd")
const StrategyTable := preload("res://tools/bot/strategy_table.gd")

## The strategy rows and tunables (LT-101); a test may assign a table from parse_text().
var table: StrategyTable = StrategyTable.default()
var cfg: GameConfig
var score_cache := {}  ## shared with the harness: def id -> Array of [score, cell], best first
var upgrades := true  ## false with --upgrades=0
var lighthouse := true  ## false with --lighthouse=0
var flare := true  ## false with --flare=0
var branch_override := {}  ## tower def id -> branch from --branch=, wins over the row's branches
var shadowed_builds := 0  ## LT-70: mundane towers placed inside a shadow radius, this run
## LT-182 §2: barricades the policy built / removed again the same day (a fire-lowering
## detour), this run. Not in RUN lines (the events tallies carry them); tests read them.
var barricades_built := 0
var barricades_reverted := 0
## Cells whose barricade was reverted (a fire-lowering detour) this run, cell -> true:
## barricade_cell skips them, so the next day tries the next candidate. Reset per run.
var barricades_skip := {}
## LT-247 §2.2: the standing dams the policy built (cell -> true; reset per run like
## barricades_skip) and how many it built this run (a RUN key).
var dam_cells := {}
var dams_built := 0
## LT-216 §1 (rooms on only): days the purchases ended saving for a room or its beam level
## (a RUN key), the targets ("tower:<id>", "branch:<t>.<b>", "room:<id>" for the Shrine) the
## bot found unreachable (target -> true; a RUN key), and the day locked_waits last counted.
## Reset per run like barricades_skip. LT-290 §7: slot_beams, the beam levels bought because no
## place was free for a regular room (a RUN key).
var locked_waits := 0
var slot_beams := 0
var unreachable := {}
var _waited_day := -1
## LT-216 §8 (F1): the day a build found no cell while own_first held; own_first is false for
## the rest of that day (cells can free up later: towers and barricades leave the board).
var _own_no_cell_day := -1
## LT-205: best_cell_on's cache (a side's routes -> def id -> [score, cell] list) and
## side_cover's cache of the best buildable cell's exposure (key [routes, range, min_range]).
## Both are keyed by the routes, so they stay valid across runs of one harness.
var side_cache := {}
var _best_exposure := {}
var _cover_cells := {}  ## cover_cells' cache, key [side, routes, build ids]
var _cover_sets := {}  ## cover_set's cache, key [side, routes, def id]

## LT-205: a tower covers a side it does not stand on when its exposure to that side's routes
## is at least 1 / COVER_SHARE_DIV of the best buildable cell's (same range). 2: half. The
## LT-197 trace's land towers next to L reach 2 sea route cells against 18-28 for the best sea
## cell, so they do not count for the sea; a rifleman at the centre (6 against ~18) neither.
const COVER_SHARE_DIV := 2

## LT-216 §1: try_room's results. BLOCKED: the room's sanity_reserve fails the row's cap guard
## (the caller treats it like a blocked occult item of the row).
enum { ROOM_BOUGHT, ROOM_SAVE, ROOM_SKIP, ROOM_BLOCKED }

## The next build of `strat` at order index `i`: its row's `prefix`, then its `cycle`
## repeated. A "fallback" row (occult) whose cap guard blocks an occult cycle item returns
## its `fallback` tower while the run has fewer than `fallback_max` of them, else "" (save).
## A "skip" row (mixed) returns its item as is; act() skips a blocked one.
func order(strat: String, i: int, sim: SimDriver, built: Dictionary) -> String:
	var r := table.row(strat)
	assert(not r.is_empty(), "unknown strategy " + strat)
	var prefix: Array = r.prefix
	if i < prefix.size():
		return prefix[i]
	var cycle: Array = r.cycle
	var id: String = cycle[(i - prefix.size()) % cycle.size()]
	if r.on_blocked == "fallback" and cfg.towers[id].kind == "occult" \
			and not cap_allows(sim, strat, cfg.towers[id].levels[0].sanity_reserve):
		return r.fallback if built.get(r.fallback, 0) < r.fallback_max else ""
	return id


## LT-216 (owner S9 "Сначала своя башня"): the row's own tower, the first item of its
## `prefix` then `cycle` that is neither the table's post_tower (the rifleman) nor the row's
## `fallback`; "" for a row with none (then own_first never holds).
func own_tower(strat: String) -> String:
	var r := table.row(strat)
	for id: String in r.prefix + r.cycle:
		if id != table.post_tower and id != r.fallback:
			return id
	return ""


## LT-216 (rooms on only): whether act puts the next build item (with its room chain, rule R)
## before the lighthouse and the tower upgrades: fronts_ready, and the row's own tower has not
## stood yet this run (`built`, the harness's build counts), is not unreachable and passes the
## row's cap guard (a cap-blocked own tower would hold the upgrades back for good), nor does
## the next room on its way (LT-216 §8, F1; nothing is marked unreachable, §1), and no build
## found a free cell today while it held (_own_no_cell_day; retried the next day).
func own_first(sim: SimDriver, strat: String, built: Dictionary, build_first: int) -> bool:
	var own := own_tower(strat)
	if own == "" or built.get(own, 0) > 0 or _own_no_cell_day == day_of(sim):
		return false
	var key := RoomsConfig.tower_target(own)
	if unreachable.has(key) \
			or not cap_allows(sim, strat, cfg.towers[own].levels[0].sanity_reserve):
		return false
	if sim.room_locked(key):
		var room := room_to_buy(sim, key)
		if room != "" and not cap_allows(sim, strat, cfg.rooms.rooms[room].sanity_reserve):
			return false
	return fronts_ready(sim, strat, build_first)


## The cap guard (LT-23 §4): true when `strat` has no `cap_floor`, or reserving `delta` more
## leaves sanity_cap >= its floor (a delta <= 0 always passes).
func cap_allows(sim: SimDriver, strat: String, delta: float) -> bool:
	var floor_cap: Variant = table.row(strat).get("cap_floor")  # unknown strategy, null: none
	if floor_cap == null or delta <= 0.0:
		return true
	return sim.board_snapshot().sanity_cap - delta >= floor_cap


## At night (a wave) only tries buy_sanity() (rows with `buy_sanity`: occult, mixed), fires
## the flare and deploys reserve posts (LT-32). By day sells every relic, buys as many
## purchases (builds, then upgrades per the header) as affordable, tops the crew reserve up
## to the table's crew_reserve (LT-32) and in BUILD then calls the wave. LT-182: once the
## board has build_first towers at the start of the day, the barricade policy
## (day_barricades) runs before the purchases. Returns the new build-order index.
## LT-205: "build_first towers" is fronts_ready: on a two-front map whose look-ahead window
## holds both sides, each side needs build_first towers covering it (or no free cell left that
## would add cover, see short_side) before barricades, oil,
## the lighthouse and upgrades, and while a side is short the next build goes to that side's
## routes (short_side, Placement.best_cell_on).
## LT-216 §1 (rooms on only; rooms off issues exactly the commands it did before): rule R, a
## room is bought only because something the row wants is locked. From day `shrine_night`,
## once fronts_ready, the Shrine chain comes right after the oil; a locked L3 pick goes through
## next_upgrade's room; a locked build item buys its room chain (try_room) or, before
## fronts_ready, becomes the table's post_tower (early fill, owner Q2). Until the row's own
## tower has stood once (own_first, owner S9 "Сначала своя башня"), the next build item comes
## before the lighthouse and the tower upgrades.
func act(sim: SimDriver, strat: String, idx: int, built: Dictionary) -> int:
	if table.row(strat).buy_sanity:
		sim.issue("buy_sanity", [])  # refused unless exit_rule is "buyout" and state is MADNESS
	if sim.board_snapshot().phase == SimEnums.Phase.WAVE:
		night_flare(sim)
		night_posts(sim)
		return idx  # LT-27 §3: night; builds, upgrades and sales are day only
	sim.issue("sell_relics", [""])  # refused with an empty stash
	var lighthouse_refused := false  # a refused lighthouse buy falls through to the builds
	var build_first := table.build_first
	if fronts_ready(sim, strat, build_first):
		day_barricades(sim)
	var topped := not flare  # LT-57: the oil reserve comes after the build_first towers
	var rooms := sim.rooms_on()
	var r := table.row(strat)
	var shrine_done := not rooms  # LT-216: the Shrine step is over for today
	var room_skips := 0  # LT-216: build items passed over today for a room (loop guard)
	while true:
		if not topped and fronts_ready(sim, strat, build_first):
			topped = true
			while sim.board_snapshot().oil < bot_oil_target(sim) \
					and sim.issue("buy_oil", []) == SimCommand.CommandResult.OK:
				pass  # refused: no oil block, full, or too poor
		if not shrine_done:
			var step := shrine_step(sim, strat, build_first)
			if step == ROOM_SAVE:
				break
			if step == ROOM_BOUGHT:
				continue
			shrine_done = step != -1  # -1: fronts not ready yet, ask again after the next build
		var own_pending := rooms and own_first(sim, strat, built, build_first)
		if upgrades and lighthouse and not lighthouse_refused and not own_pending \
				and fronts_ready(sim, strat, build_first) and lighthouse_next(sim, strat):
			if sim.issue("upgrade_lighthouse", []) != SimCommand.CommandResult.OK:
				lighthouse_refused = true
			continue
		if upgrades and not own_pending and fronts_ready(sim, strat, build_first):
			var up := next_upgrade(sim, strat)
			if not up.is_empty():
				if not buy_upgrade(sim, strat, up):
					break
				continue
		var id := order(strat, idx, sim, built)
		if table.row(strat).on_blocked == "skip" and cfg.towers[id].kind == "occult" \
				and not cap_allows(sim, strat, cfg.towers[id].levels[0].sanity_reserve):
			idx += 1  # blocked occult item: skip to the next one in the order
			continue
		if rooms and id != "" and sim.room_locked(RoomsConfig.tower_target(id)):
			# LT-216 §1 rule R: the item is locked behind a room.
			var key := RoomsConfig.tower_target(id)
			var step := ROOM_SKIP
			if not fronts_ready(sim, strat, build_first):
				# Early fill (owner Q2): the table's post_tower (the rifleman) instead.
				id = table.post_tower
				if sim.room_locked(RoomsConfig.tower_target(id)):
					break
				step = -1
			elif not unreachable.has(key):
				step = try_room(sim, strat, room_to_buy(sim, key), key)
			if step == ROOM_BOUGHT:
				continue  # the build is tried again
			if step == ROOM_SAVE:
				break
			if step == ROOM_BLOCKED and r.on_blocked == "fallback":
				# Like order()'s blocked occult item: the fallback tower while under
				# fallback_max, else upgrade-or-save below.
				id = r.fallback if built.get(r.fallback, 0) < r.fallback_max else ""
			elif step != -1:
				idx += 1  # unreachable, skipped or (a "skip" row) cap-blocked: next item
				room_skips += 1
				if room_skips > r.prefix.size() + r.cycle.size():
					break  # every item of the order is out of reach today
				continue
		if id == "":
			# A "fallback" row (occult), blocked and out of fallback towers: any upgrade that
			# passes the cap guard if there is one (even below build_first towers), else save.
			var up := next_upgrade(sim, strat) if upgrades else []
			if up.is_empty() or not buy_upgrade(sim, strat, up):
				break
			continue
		var cell := Placement.NO_CELL
		var short := short_side(sim, strat, build_first)
		if short != "":
			# LT-206: only cells where this tower would count as the short side's cover.
			var only := cover_set(sim, short, id)
			if not only.is_empty():
				cell = Placement.best_cell_on(cfg, sim, id, side_cache, side_routes(sim, short), only)
		# One side in the window, none short, or no free cell where `id` would cover the short
		# side (LT-206: then the build goes where it scores best, as before LT-205).
		if cell == Placement.NO_CELL:
			cell = Placement.best_cell(cfg, sim, id, score_cache, table.front_lookahead)
		if cell == Placement.NO_CELL and own_pending:
			# LT-216 §8 (F1): no cell for the build own_first put first: let the lighthouse
			# and the upgrades through for the rest of the day.
			_own_no_cell_day = day_of(sim)
			continue
		var in_sign := cfg.towers[id].kind == "mundane" and Placement.in_shadow_radius(sim, cell)
		if cell == Placement.NO_CELL or sim.issue("build", [id, cell]) != SimCommand.CommandResult.OK:
			break
		if in_sign:
			shadowed_builds += 1
		built[id] = built.get(id, 0) + 1
		idx += 1
	hire_reserve(sim)
	if sim.board_snapshot().phase == SimEnums.Phase.BUILD:
		sim.issue("call_wave", [])
	return idx


## Whether the lighthouse level is the next purchase: one is left and its cost is at most
## the cheapest tower upgrade's (or no tower upgrade is left). LT-216: a locked L3 pick
## (next_upgrade's room) compares the branch's upgrade_cost; the room's cost is not counted.
func lighthouse_next(sim: SimDriver, strat: String) -> bool:
	var cost := sim.lighthouse_upgrade_cost()
	if cost == 0:
		return false
	var up := next_upgrade(sim, strat)
	return up.is_empty() or cost <= _upgrade_cost(sim, up)


## The gold of next_upgrade's pick `up`: the target level's upgrade_cost; for a locked L3
## pick (LT-216, upgrade_target_of is null) the tower def's branch level's.
func _upgrade_cost(sim: SimDriver, up: Array) -> int:
	if up.size() > 2 and up[2] != "":
		var t := sim.board_snapshot().tower(up[0])
		return t.def.branches[up[1]].upgrade_cost
	return sim.upgrade_target_of(up[0], up[1]).upgrade_cost


## LT-216: buys next_upgrade's pick `up`; true when the day's loop goes on. Rooms off (or an
## open pick): the upgrade command, true when accepted. A locked L3 pick (up[2] = its room):
## try_room; BOUGHT goes on (the upgrade is picked again), SKIP goes on with the branch marked
## unreachable (next_upgrade then passes it over), SAVE ends the day's purchases.
func buy_upgrade(sim: SimDriver, strat: String, up: Array) -> bool:
	if up.size() < 3 or up[2] == "":
		return sim.issue("upgrade", [up[0], up[1]]) == SimCommand.CommandResult.OK
	var t := sim.board_snapshot().tower(up[0])
	var key := RoomsConfig.branch_target(t.def.id, up[1])
	var step := try_room(sim, strat, up[2], key)
	if step == ROOM_BLOCKED:
		return false  # next_upgrade already passes cap-blocked rooms over; defensive
	return step != ROOM_SAVE


## LT-57 §5: oil the bot keeps by day: one flare (Simulation.flare_cost_oil), 0 without a
## flare block. Not Simulation.oil_for_flare: that is a click's batch (up to the cap), the
## bot stops at one flare's worth.
static func bot_oil_target(sim: SimDriver) -> int:
	return sim.flare_cost_oil()


## Night: fires the flare when at least the table's `flare_min_live` live enemies (reals and
## fakes, as a player sees them) are on the map (LT-69: the flare lights the whole map; e.lit
## is not the count, it is set by the beams before firing). Refused on cooldown or without oil.
func night_flare(sim: SimDriver) -> void:
	if not flare:
		return
	if live_count(sim) >= table.flare_min_live:
		sim.issue("fire_flare", [])


## LT-32 §5: real towers on the board (reserve posts are not towers; by day none stand).
static func tower_count(sim: SimDriver) -> int:
	var n := 0
	for t in sim.board_snapshot().towers:
		if not t.post:
			n += 1
	return n


## LT-205: the sides ("land", "sea") of the routes of the next front_lookahead waves
## (sim.upcoming_routes(0 .. K-1)), in wave order (route_ids order within a wave), without
## repeats. Empty on a one-front map (route_side is "").
func window_sides(sim: SimDriver) -> Array:
	var out: Array = []
	for j in table.front_lookahead:
		for r: Dictionary in sim.upcoming_routes(j):
			var sd := cfg.map.route_side(r["id"])
			if sd != "" and sd not in out:
				out.append(sd)
	return out


## LT-205: the routes of `side` of the first wave in the look-ahead window that has any,
## [[id, cells], ...] (Placement.route_key's shape); [] when no wave in the window has one.
func side_routes(sim: SimDriver, side: String) -> Array:
	for j in table.front_lookahead:
		var out: Array = []
		for r: Dictionary in sim.upcoming_routes(j):
			if cfg.map.route_side(r["id"]) == side:
				out.append([r["id"], r["cells"]])
		if not out.is_empty():
			return out
	return []


## LT-205: the real towers (not posts, as tower_count) that cover `side`: those standing on
## it (MapDef.side_of) and those whose exposure (current range) to side_routes(side) is at
## least 1 / COVER_SHARE_DIV of the best buildable cell's for the same range, and > 0.
## Known limit (LT-205 review F2): the threshold is the best buildable cell's exposure,
## occupied cells included (best_exposure), not the best free cell's as LT-197 worded it: it
## stays fixed as the side fills, so an off-side tower never counts more as cells run out.
func side_cover(sim: SimDriver, side: String) -> int:
	var routes := side_routes(sim, side)
	var m := cfg.map
	var want := -1 if side == MapDef.FRONTS[0] else 1
	var n := 0
	for t in sim.board_snapshot().towers:
		if t.post:
			continue
		# Known limit (LT-205 review F3): a tower standing on the side counts even when it misses
		# the side's routes of the window (e.g. it guards sea_1 and the next sea wave uses only
		# sea_2), so a second entry of the same side gets no build of its own.
		if m.side_of(t.cell) == want:
			n += 1
			continue
		var e := 0
		for r: Array in routes:
			e += Placement.exposure(m.grid, t.cell, r[1], t.stats.range_cells, t.stats.min_range)
		if e > 0 and e * COVER_SHARE_DIV >= best_exposure(routes, t.stats.range_cells, t.stats.min_range):
			n += 1
	return n


## LT-205: the highest exposure to `routes` of any buildable cell (free or not) for a tower of
## range `rng` / min range `min_rng`; cached by [routes, rng, min_rng].
func best_exposure(routes: Array, rng: float, min_rng: float) -> int:
	var key := [routes, rng, min_rng]
	if _best_exposure.has(key):
		return _best_exposure[key]
	var m := cfg.map
	var best := 0
	for c in m.grid.cells():
		if not m.is_buildable(c):
			continue
		var e := 0
		for r: Array in routes:
			e += Placement.exposure(m.grid, c, r[1], rng, min_rng)
		best = maxi(best, e)
	_best_exposure[key] = best
	return best


## LT-205: the first side (window order) with fewer than `k` covering towers and at least one
## free cell in cover_cells (a build there would add cover), when the look-ahead window holds
## both sides; "" otherwise (one-front map, a one-side window, or every side covered or
## uncoverable). An uncoverable side (no such free cell left) is skipped, so it neither blocks
## the purchases (fronts_ready) nor hides a later short side.
func short_side(sim: SimDriver, strat: String, k: int) -> String:
	var sides := window_sides(sim)
	if sides.size() < 2:
		return ""
	for sd: String in sides:
		if side_cover(sim, sd) < k and _has_free_cover_cell(sim, sd, strat):
			return sd
	return ""


## LT-205: whether the bot may buy barricades, oil, the lighthouse and upgrades: tower_count
## >= `k` and, when the window holds both sides, no side short (short_side).
func fronts_ready(sim: SimDriver, strat: String, k: int) -> bool:
	return tower_count(sim) >= k and short_side(sim, strat, k) == ""


## LT-205: the buildable cells (free or not) where an L1 tower of one of `strat`'s build ids
## (prefix, cycle, fallback) would count for `side` in side_cover and reach its routes: exposure
## to side_routes(side) > 0, and standing on the side or exposure >= 1 / COVER_SHARE_DIV of
## best_exposure. Cached by [side, routes, ids].
func cover_cells(sim: SimDriver, side: String, strat: String) -> Array:
	var r := table.row(strat)
	var ids: Array = []
	for id: String in r.prefix + r.cycle + ([r.fallback] if r.fallback != "" else []):
		if id not in ids:
			ids.append(id)
	var routes := side_routes(sim, side)
	var key := [side, routes, ids]
	if _cover_cells.has(key):
		return _cover_cells[key]
	var sets: Array = []
	for id: String in ids:
		sets.append(cover_set(sim, side, id))
	var out: Array = []
	for c in cfg.map.grid.cells():
		for st: Dictionary in sets:
			if st.has(c):
				out.append(c)
				break
	_cover_cells[key] = out
	return out


## LT-206: the buildable cells (free or not), cell -> true, where an L1 tower `id` would count
## for `side` in side_cover and reach its routes (cover_cells' rule for one def id). Cached by
## [side, routes, id].
func cover_set(sim: SimDriver, side: String, id: String) -> Dictionary:
	var routes := side_routes(sim, side)
	var key := [side, routes, id]
	if _cover_sets.has(key):
		return _cover_sets[key]
	var m := cfg.map
	var want := -1 if side == MapDef.FRONTS[0] else 1
	var lv: TowerDef.Level = cfg.towers[id].levels[0]
	var best := best_exposure(routes, lv.range_cells, lv.min_range)
	var out := {}
	for c in m.grid.cells():
		if not m.is_buildable(c):
			continue
		var e := 0
		for rt: Array in routes:
			e += Placement.exposure(m.grid, c, rt[1], lv.range_cells, lv.min_range)
		if e > 0 and (m.side_of(c) == want or e * COVER_SHARE_DIV >= best):
			out[c] = true
	_cover_sets[key] = out
	return out


func _has_free_cover_cell(sim: SimDriver, side: String, strat: String) -> bool:
	var snap := sim.board_snapshot()
	for c: Vector2i in cover_cells(sim, side, strat):
		if snap.tower_at(c) == null:
			return true
	return false


## Live enemies (reals and fakes, as a player sees them) on the map: the snapshot holds the
## live ones only.
static func live_count(sim: SimDriver) -> int:
	return sim.snapshot().enemies.size()


## LT-32 §5, night: when at least the table's `post_min_live` live enemies are on the map,
## deploys the reserve as posts: crew kinds in crew.json order, each while its reserve holds
## a post's crew, at the best free cell of the table's `post_tower` (LT-139; shipped: the
## rifleman, as a post fights as one), until a
## deploy is refused. No-op with crew off or an empty reserve (crew_reserve 0).
func night_posts(sim: SimDriver) -> void:
	if not cfg.crew_on() or sim.crew_reserve().is_empty():
		return
	if live_count(sim) < table.post_min_live:
		return
	for kind: String in cfg.crew.crews:
		if not cfg.crew.crews[kind].posts:
			continue  # LT-222: Initiates (`"post": false`) stand no posts
		while sim.crew_reserve().get(kind, 0) >= cfg.crew.post_of(kind).crew:
			var cell := Placement.best_cell(cfg, sim, table.post_tower, score_cache)
			if cell == Placement.NO_CELL or sim.issue("deploy", [kind, cell]) != SimCommand.CommandResult.OK:
				return


## LT-32 §5, day (after the purchases): hires the cheapest crew kind (ties: crew.json order;
## a post is the same whoever stands there) while the whole reserve is below the table's
## `crew_reserve` and the hire is accepted. No-op with crew off or crew_reserve 0.
## LT-216: only kinds the sim lets hire now (can_hire_kind: rooms off, every kind; rooms on,
## the kinds whose room stands).
func hire_reserve(sim: SimDriver) -> void:
	if table.crew_reserve <= 0 or not cfg.crew_on():
		return
	var cheapest := ""
	for kind: String in cfg.crew.crews:
		if not sim.can_hire_kind(kind):
			continue
		if cheapest == "" or cfg.crew.crews[kind].hire < cfg.crew.crews[cheapest].hire:
			cheapest = kind
	if cheapest == "":
		return
	while _reserve_total(sim) < table.crew_reserve \
			and sim.issue("hire", [cheapest]) == SimCommand.CommandResult.OK:
		pass


## LT-182 §2, day: the barricade policy; no-op with the table's barricade_max 0 (shipped) or
## barricades off. 1. Repairs every damaged standing barricade in id order until a repair is
## refused. 2. Builds at most one barricade while live ones are below min(barricade_max, the
## sim's cap), on Placement.barricade_cell. 3. If that build re-planned the next wave's routes
## (a detour) and lowered Placement.route_fire, removes it the same day (full refund) and the
## policy is done for the day; that cell is never tried again this run (barricades_skip), so
## the next day's build tries the next candidate. Never removes a barricade otherwise.
## LT-247 §2.2: with the table's barricade_flood > 0, day_dams runs between 1 and 2 (the dam
## goes first on a flood eve); dams count toward barricade_max. With barricade_flood 0
## (shipped) it is skipped before any call, so the commands are the LT-182 policy's.
func day_barricades(sim: SimDriver) -> void:
	if table.barricade_max <= 0 or not sim.barricades_on():
		return
	var damaged: Array[int] = []
	for b in sim.board_snapshot().barricades:
		if b.hp < b.max_hp:
			damaged.append(b.id)
	for id in damaged:
		if sim.issue("repair_barricade", [id]) != SimCommand.CommandResult.OK:
			break  # refused (gold): no more repairs today
	if table.barricade_flood > 0:
		day_dams(sim)
	var snap := sim.board_snapshot()
	if snap.barricades.size() >= mini(table.barricade_max, snap.barricade_cap):
		return
	var cell := Placement.barricade_cell(sim, table.barricade_min_cover, barricades_skip)
	if cell == Placement.NO_CELL:
		return
	var routes_before := Placement.route_key(sim)
	var fire_before := Placement.route_fire(sim)
	if sim.issue("build_barricade", [cell]) != SimCommand.CommandResult.OK:
		return
	barricades_built += 1
	if Placement.route_key(sim) == routes_before or Placement.route_fire(sim) >= fire_before:
		return  # a breach (routes unchanged) or a detour that keeps the fire: kept
	for b in sim.board_snapshot().barricades:
		if b.cell == cell:
			if sim.issue("remove_barricade", [b.id]) == SimCommand.CommandResult.OK:
				barricades_reverted += 1
				barricades_skip[cell] = true
			return


## LT-247 §2.2: the dams of a day. Forgets dams that no longer stand. 1. If the next wave has no
## sea-level flood (flood_level 0), removes every standing dam (refund) and is done. 2. Else,
## while standing dams are below barricade_flood and Placement.dam_cell finds a cell keeping at
## least barricade_flood_min cells dry: builds it, re-scoring with it standing. At the bot's
## limit min(barricade_max, the sim's cap) it first removes the route-fire barricade with the
## least Placement.cover (ties: lowest id), only when a dam would qualify and gold is at least
## the barricade cost. Dams never enter barricades_skip nor the detour revert.
func day_dams(sim: SimDriver) -> void:
	var standing := {}
	for b in sim.board_snapshot().barricades:
		if dam_cells.has(b.cell):
			standing[b.cell] = b.id
	dam_cells = {}
	for c: Vector2i in standing:
		dam_cells[c] = true
	if sim.board_snapshot().flood_level <= 0:
		for c: Vector2i in standing:
			if sim.issue("remove_barricade", [standing[c]]) == SimCommand.CommandResult.OK:
				dam_cells.erase(c)
		return
	while dam_cells.size() < table.barricade_flood:
		var snap := sim.board_snapshot()
		var full := snap.barricades.size() >= mini(table.barricade_max, snap.barricade_cap)
		var cell := Placement.dam_cell(sim, table.barricade_flood_min,
			snap.barricades.size() >= snap.barricade_cap)
		if cell == Placement.NO_CELL:
			return
		if full:
			if snap.gold < sim.config.barricades.cost or not _free_fire_slot(sim):
				return
			cell = Placement.dam_cell(sim, table.barricade_flood_min)
			if cell == Placement.NO_CELL:
				return
		if sim.issue("build_barricade", [cell]) != SimCommand.CommandResult.OK:
			return
		dam_cells[cell] = true
		dams_built += 1


## LT-247 §2.2 (Q2 a): removes the route-fire (non-dam) barricade with the least Placement.cover,
## ties the lowest id; false when there is none or the removal is refused.
func _free_fire_slot(sim: SimDriver) -> bool:
	var found := false
	var weakest := 0
	var weakest_cover := 0
	for b in sim.board_snapshot().barricades:  # id order
		if dam_cells.has(b.cell):
			continue
		var n := Placement.cover(sim, b.cell)
		if not found or n < weakest_cover:
			found = true
			weakest = b.id
			weakest_cover = n
	return found and sim.issue("remove_barricade", [weakest]) == SimCommand.CommandResult.OK


static func _reserve_total(sim: SimDriver) -> int:
	var n := 0
	for kind: String in sim.crew_reserve():
		n += int(sim.crew_reserve()[kind])
	return n


## The bot's next upgrade as [tower_id, branch], or [] when no tower can go further for it:
## the cheapest target (gold) over the towers in id order, ties -> lower id. Skips a tower
## whose L3 pick is missing from the row's `branches` (and `branch_override`) or has_pending(),
## and (rows with a `cap_floor`) an upgrade whose reserve delta fails the cap guard.
## LT-216 (rooms on only): [tower_id, branch, room]. An L2 tower whose pick is locked is a
## candidate at the branch's upgrade_cost, with room = room_to_buy of the branch (unless the
## branch is unreachable or the room fails the cap guard); room is "" for an open upgrade.
## Rooms off keeps the two-element form.
func next_upgrade(sim: SimDriver, strat: String) -> Array:
	var picks: Dictionary = table.row(strat).get("branches", {}).duplicate()
	picks.merge(branch_override, true)
	var rooms := sim.rooms_on()
	var best: Array = []
	var best_cost := 0
	for t in sim.board_snapshot().towers:
		if t.post:
			continue  # LT-32: a reserve post is not a tower (none stand by day)
		var branches := sim.upgrade_branches_of(t.id)
		var room := ""
		var target: TowerDef.Level = null
		if rooms and t.level == TowerDef.LEVEL_COUNT - 1:
			# L2 with rooms on: upgrade_branches_of hides a locked branch.
			var pick: String = picks.get(t.def.id, "")
			if pick == "":
				continue
			if not branches.has(pick):
				var key := RoomsConfig.branch_target(t.def.id, pick)
				if unreachable.has(key) or not sim.room_locked(key):
					continue
				room = room_to_buy(sim, key)
				if room == "" or not cap_allows(sim, strat, cfg.rooms.rooms[room].sanity_reserve):
					continue
				target = t.def.branches.get(pick)
			else:
				target = sim.upgrade_target_of(t.id, pick)
			branches = PackedStringArray([pick])
		else:
			if branches.is_empty():
				continue
			var b := ""
			if branches[0] != "":
				b = picks.get(t.def.id, "")
				if b == "":
					continue
			branches = PackedStringArray([b])
			target = sim.upgrade_target_of(t.id, b)
		var branch: String = branches[0]
		if target == null or target.has_pending():
			continue
		if not cap_allows(sim, strat, sim.reserve_delta(t.def.id, t.stats, target)):
			continue
		if best.is_empty() or target.upgrade_cost < best_cost \
				or (target.upgrade_cost == best_cost and t.id < best[0]):
			best = [t.id, branch, room] if rooms else [t.id, branch]
			best_cost = target.upgrade_cost
	return best


## LT-216 §1: the day of the board: the build phase before wave d is day d (wave_index + 1).
static func day_of(sim: SimDriver) -> int:
	return sim.board_snapshot().wave_index + 1


## LT-216 §1: the next unbuilt room on the way to opening `target` ("tower:<id>" or
## "branch:<tower>.<a|b>"): the first of cfg.rooms.openers_of(target) (rooms.json order), its
## chain = its `needs` depth-first in the listed order, prerequisites first. "" when the target
## is open (some opener stands) or nothing opens it.
func room_to_buy(sim: SimDriver, target: String) -> String:
	var openers := cfg.rooms.openers_of(target)
	if openers.is_empty():
		return ""
	var built := sim.rooms_built()
	for id in openers:
		if built.has(id):
			return ""
	return _first_unbuilt(openers[0], built, {})


## The first unbuilt room of `id`'s chain (its needs depth-first, then itself); "" when the
## whole chain stands. `seen` guards a shared prerequisite (config rejects cycles).
func _first_unbuilt(id: String, built: Dictionary, seen: Dictionary) -> String:
	if built.has(id) or seen.has(id):
		return ""
	seen[id] = true
	for n in cfg.rooms.rooms[id].needs:
		var first := _first_unbuilt(n, built, seen)
		if first != "":
			return first
	return id


## LT-216 §1: one step toward `room` (for `target`, marked unreachable on SKIP). Returns
## ROOM_BLOCKED when the room's sanity_reserve fails the row's cap guard (nothing issued);
## else issues build_room when can_build_room is OK -> ROOM_BOUGHT; NOT_ENOUGH_GOLD ->
## ROOM_SAVE; NO_FREE_SLOT on a regular room (LT-290: any non-sea room) -> the next beam level
## (lighthouse flag on, a level left): accepted -> ROOM_BOUGHT (slot_beams + 1), refused for
## gold -> ROOM_SAVE, else ROOM_SKIP; NO_FREE_SLOT on a sea room (the water hut is taken), any
## other refusal or room "" -> ROOM_SKIP. ROOM_SAVE adds 1 to locked_waits once per day. The
## slot is always "" (LT-290 §7: the data-order auto-pick, the same in every strategy).
func try_room(sim: SimDriver, strat: String, room: String, target: String) -> int:
	if room == "":
		return _skip(target)
	var def: RoomsConfig.Room = cfg.rooms.rooms[room]
	if not cap_allows(sim, strat, def.sanity_reserve):
		return ROOM_BLOCKED
	var res := sim.can_build_room(room)
	if res == SimCommand.CommandResult.OK:
		res = sim.issue("build_room", [room, ""])
		if res == SimCommand.CommandResult.OK:
			return ROOM_BOUGHT
	if res == SimCommand.CommandResult.NOT_ENOUGH_GOLD:
		return _save(sim)
	if res == SimCommand.CommandResult.NO_FREE_SLOT and not def.sea \
			and lighthouse and sim.lighthouse_upgrade_cost() > 0:
		var beam := sim.issue("upgrade_lighthouse", [])
		if beam == SimCommand.CommandResult.OK:
			slot_beams += 1
			return ROOM_BOUGHT
		if beam == SimCommand.CommandResult.NOT_ENOUGH_GOLD:
			return _save(sim)
	return _skip(target)


func _save(sim: SimDriver) -> int:
	var day := day_of(sim)
	if _waited_day != day:
		_waited_day = day
		locked_waits += 1
	return ROOM_SAVE


func _skip(target: String) -> int:
	unreachable[target] = true
	return ROOM_SKIP


## LT-216 §1 (owner Q1): the Shrine step of act. -1 while fronts_ready is false (asked again
## later the same day); ROOM_SKIP (nothing to do) when shrine_night is 0, the day is before
## it, the table has no Shrine, it stands, or it is unreachable or cap-blocked; else try_room
## on the next room of its chain (ROOM_BOUGHT / ROOM_SAVE / ROOM_SKIP, target "room:<id>").
func shrine_step(sim: SimDriver, strat: String, build_first: int) -> int:
	var shrine := _shrine_id()
	if table.shrine_night <= 0 or shrine == "" or day_of(sim) < table.shrine_night:
		return ROOM_SKIP
	var key := "room:" + shrine
	var built := sim.rooms_built()
	if built.has(shrine) or unreachable.has(key):
		return ROOM_SKIP
	if not fronts_ready(sim, strat, build_first):
		return -1
	var step := try_room(sim, strat, _first_unbuilt(shrine, built, {}), key)
	return ROOM_SKIP if step == ROOM_BLOCKED else step


## The Shrine: the first room (rooms.json order) that sets the night luck; "" when none.
func _shrine_id() -> String:
	for id: String in cfg.rooms.rooms:
		if cfg.rooms.rooms[id].night_luck > 0.0:
			return id
	return ""

