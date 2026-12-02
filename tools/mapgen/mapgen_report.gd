extends SceneTree
## LT-130 §5, LT-141 §3: the map generator report. Run through scripts/mapgen-report.sh. Args
## after `--`:
##   --preset small|large|two_front  (default large: 32x18, 1-4 entries; small: 24x16, 1-3
##   entries; two_front: LT-168 57x18, 1-4 entries per side)
##   --seeds N (default 1000)  --from S (default 1)  --params f.json (MapGenParams.from_dict
##   overrides on the preset)  --share N (rock_share_pct, over the params)  --maps (one line
##   per map)  --out report.json
## Reject rates: attempt-level = rejected attempts / all attempts; seed-level = seeds that hit the
## attempt cap (no map) / seeds. Time per map = the attempts of one seed, retries included; the
## tool runs MapGenerator.generate's loop itself to time attempt() and check() apart.
## LT-188 (LT-168 §4.2): on a two-front map (fronts 2) each map line groups the per-route fields
## by side (west, east) with the side's C3, and the summary adds per-side medians; a one-front
## map's output is unchanged.

const DEFAULT_SEEDS := 1000
const PASS_REJECT_PCT := 30.0
const PASS_P95_MS := 200.0
const PASS_P95_MS_TWO_FRONT := 1000.0  ## LT-201: two-front maps are 1.8x the cells
## Per-route keys of side_stats(), pooled per side for the two-front medians.
const SIDE_ROUTE_KEYS: PackedStringArray = ["len", "segs", "chokes", "cells", "cut", "detour"]
## Per-map keys pooled for the two-front medians (c3: per side; the rest per map).
const TWO_FRONT_MAP_KEYS: PackedStringArray = ["c8", "rift", "overlap"]


func _initialize() -> void:
	quit(_main())


func _main() -> int:
	var args := OS.get_cmdline_user_args()
	var preset := _opt(args, "--preset", "large")
	var seeds := int(_opt(args, "--seeds", str(DEFAULT_SEEDS)))
	var first := int(_opt(args, "--from", "1"))
	var params_file := _opt(args, "--params", "")
	var out_file := _opt(args, "--out", "")
	var per_map := args.has("--maps")
	var share := _opt(args, "--share", "")
	var p: MapGenParams
	match preset:
		"small":
			p = MapGenParams.p1_small()
		"large":
			p = MapGenParams.p1_large()
		"two_front":
			p = MapGenParams.two_front()
		_:
			printerr("unknown --preset \"%s\" (small|large|two_front)" % preset)
			return 2
	if seeds < 1:
		printerr("--seeds must be >= 1")
		return 2
	if params_file != "":
		var loaded := load_params(params_file, p)
		if loaded.is_empty():
			return 2
		p = loaded[0]
	if share != "":
		if not share.is_valid_int() or int(share) < 0 or int(share) > 100:
			printerr("--share must be an integer in 0..100")
			return 2
		p.rock_share_pct = int(share)
	print("mapgen-report: preset=%s %s %dx%d entries %d-%d seeds %d..%d attempt_cap=%d share=%d%s" % [
		preset, p.grid_kind, p.width, p.height, p.entries_min, p.entries_max, first,
		first + seeds - 1, p.attempt_cap, p.rock_share_pct,
		" params=" + params_file if params_file != "" else ""])
	var ms: Array[float] = []
	var accepted := 0
	var capped := 0
	var attempts_total := 0
	var rejected_total := 0
	var first_pass := 0
	var hist := {}
	var slow_seed := first
	var slow_ms := -1.0
	var lines: Array[String] = []
	var usec := PackedInt64Array([0, 0])  # attempt(), check() over every attempt
	var pooled := {"segs": [], "chokes": [], "cells": [], "cut": [], "detour": [], "c5": [],
		"islands": []}
	var two_front := p.fronts == 2
	var side_pooled := _side_pool()  # two-front only: per side, then per key
	for s in range(first, first + seeds):
		var t0 := Time.get_ticks_usec()
		var res := generate_timed(s, p, usec)
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		ms.append(dt)
		if dt > slow_ms:
			slow_ms = dt
			slow_seed = s
		attempts_total += res.attempts
		rejected_total += res.rejects.size()
		if res.map != null:
			accepted += 1
			if res.attempts == 1:
				first_pass += 1
			var st := map_stats(res)
			for key: String in ["segs", "chokes", "cells", "cut", "detour"]:
				(pooled[key] as Array).append_array(st[key])
			(pooled["c5"] as Array).append(st["c5"])
			(pooled["islands"] as Array).append((st["islands"] as Array)[0])
			if two_front:
				_pool_sides(side_pooled, res)
		else:
			capped += 1
		for r in res.rejects:
			for code in r:
				hist[code] = int(hist.get(code, 0)) + 1
		var line := map_line(s, res, p.rock_share_pct)
		lines.append(line)
		if per_map:
			print(line)
	ms.sort()
	var mean := 0.0
	for v in ms:
		mean += v
	mean /= ms.size()
	var p95: float = ms[mini(ms.size() - 1, int(ceil(0.95 * ms.size())) - 1)]
	var reject_pct := 100.0 * rejected_total / maxi(1, attempts_total)
	var seed_pct := 100.0 * capped / seeds
	print("--- summary (preset %s)" % preset)
	print("seeds: %d  accepted: %d  cap failures: %d" % [seeds, accepted, capped])
	print("reject rate, attempt-level (rejected attempts / all attempts): %.1f%% (%d / %d)" % [
		reject_pct, rejected_total, attempts_total])
	print("reject rate, seed-level (seeds with no map / seeds): %.1f%%" % seed_pct)
	print("first-attempt pass rate: %.1f%%" % (100.0 * first_pass / seeds))
	var codes := PackedStringArray()
	for code in MapGenerator.REASON_ORDER:
		if hist.has(code):
			codes.append("%s x%d" % [code, hist[code]])
	print("rejects by reason (an attempt counts under each code it failed): %s" % (
		", ".join(codes) if not codes.is_empty() else "none"))
	var shares := PackedStringArray()
	for code in MapGenerator.REASON_ORDER:
		if hist.has(code):
			shares.append("%s %.1f%%" % [code, 100.0 * int(hist[code]) / maxi(1, attempts_total)])
	print("reject share per code (attempts failing it / all attempts): %s" % (
		", ".join(shares) if not shares.is_empty() else "none"))
	var meds := PackedStringArray()
	for key: String in ["segs", "chokes", "cells", "cut", "detour", "c5", "islands"]:
		meds.append("%s %s" % [key, _median_text(pooled[key])])
	print("medians over accepted maps (per route; c5, islands per map): %s" % ", ".join(meds))
	if two_front:
		print("medians per side over accepted maps (per route; c3 per map where a side has 2+ routes): %s"
			% side_medians_text(side_pooled))
	print("ms per attempt: attempt() mean %.2f  check() mean %.2f (%d attempts)" % [
		usec[0] / 1000.0 / maxi(1, attempts_total), usec[1] / 1000.0 / maxi(1, attempts_total),
		attempts_total])
	print("ms per map: mean %.1f  p95 %.1f  max %.1f (seed %d)" % [mean, p95, slow_ms, slow_seed])
	var p95_bar := PASS_P95_MS_TWO_FRONT if two_front else PASS_P95_MS
	var ok := reject_pct < PASS_REJECT_PCT and p95 < p95_bar and capped == 0
	print("bar (reject < %.0f%%, p95 < %.0f ms, no cap failure): %s" % [
		PASS_REJECT_PCT, p95_bar, "PASS" if ok else "FAIL"])
	if out_file != "":
		var doc := {
			"preset": preset, "params": p.to_dict(), "from": first, "seeds": seeds,
			"accepted": accepted, "cap_failures": capped,
			"reject_rate_attempt_pct": reject_pct, "reject_rate_seed_pct": seed_pct,
			"first_attempt_pass_pct": 100.0 * first_pass / seeds, "rejects_by_reason": hist,
			"ms_mean": mean, "ms_p95": p95, "ms_max": slow_ms,
			"ms_attempt_mean": usec[0] / 1000.0 / maxi(1, attempts_total),
			"ms_check_mean": usec[1] / 1000.0 / maxi(1, attempts_total), "maps": lines,
		}
		if two_front:
			doc["side_medians"] = side_medians(side_pooled)
		var f := FileAccess.open(out_file, FileAccess.WRITE)
		if f == null:
			printerr("cannot write ", out_file, ": ", FileAccess.get_open_error())
			return 1
		f.store_string(JSON.stringify(doc, "  ", false) + "\n")
		f.close()
	return 0


## MapGenerator.generate's loop (same attempts, same result) with attempt() and check() timed:
## their microseconds are added to usec[0] and usec[1].
static func generate_timed(map_seed: int, p: MapGenParams, usec: PackedInt64Array) \
		-> MapGenerator.GenResult:
	var res := MapGenerator.GenResult.new()
	var bad := p.check()
	if not bad.is_empty():
		res.error = "params: " + "; ".join(bad)
		return res
	for a in p.attempt_cap:
		var t0 := Time.get_ticks_usec()
		var m := MapGenerator.attempt(MapRng.attempt_seed(map_seed, a), p)
		var t1 := Time.get_ticks_usec()
		var rep := MapGenerator.check(m, p)
		usec[0] += t1 - t0
		usec[1] += Time.get_ticks_usec() - t1
		res.attempts = a + 1
		res.report = rep
		if rep.passed:
			res.map = m
			return res
		res.rejects.append(rep.reasons)
	res.error = MapGenerator.cap_error(res, p, map_seed)
	return res


## Per accepted map: per-route segs (segments), chokes (chokepoint segments), cells (chokepoint
## cells), cut (cut share %), detour (the largest measured finite detour, -1 when none); per map
## c5 (field builds) and islands [count, min, median, max] (ISLAND components).
@warning_ignore("integer_division")
static func map_stats(res: MapGenerator.GenResult) -> Dictionary:
	var rep := res.report
	var segs: Array[int] = []
	var chokes: Array[int] = []
	var detour: Array[int] = []
	for ri in rep.routes.size():
		segs.append((rep.segments[ri] as Array).size())
		chokes.append((rep.chokepoints[ri] as Array).size())
		var best := -1
		for v: int in rep.detour_deltas[ri]:
			best = maxi(best, v)
		detour.append(best)
	var sizes: Array[int] = []
	for comp in MapGenerator._land_components(res.map):
		sizes.append(comp.size())
	sizes.sort()
	var isl: Array[int] = [sizes.size(), -1, -1, -1]
	if not sizes.is_empty():
		isl = [sizes.size(), sizes[0], sizes[sizes.size() / 2], sizes[sizes.size() - 1]]
	return {"segs": segs, "chokes": chokes, "cells": rep.choke_cells.duplicate(),
		"cut": rep.cut_share_pct.duplicate(), "detour": detour, "c5": rep.c5_builds,
		"islands": isl}


## `seed attempts digest[0:12] share=.. len=[..] segs=[..] chokes=[..] cells=[..] cut=[..]
## detour=[..] c5=.. islands=<n> <min>/<med>/<max> blind=[..] c3=.. rejected=[..]` (chokes:
## chokepoint segments; cells: chokepoint cells; cut: cut share %; detour: the largest measured
## finite detour, -1 none; c3: C3 shared cell share; rejected: reason codes of every rejected
## attempt before the accepted one, "|"-joined).
static func map_line(s: int, res: MapGenerator.GenResult, share := -1) -> String:
	var rej := PackedStringArray()
	for r in res.rejects:
		rej.append("|".join(r))
	var head := "seed %d attempts %d " % [s, res.attempts]
	if res.map == null:
		return head + "NO MAP rejected=[%s] %s" % [", ".join(rej), res.error]
	var rep := res.report
	var st := map_stats(res)
	var isl: Array = st["islands"]
	if res.map.two_front:
		return head + two_front_body(res, share, st) + " rejected=[%s]" % ", ".join(rej)
	return head + ("%s share=%d len=%s segs=%s chokes=%s cells=%s cut=%s detour=%s c5=%d "
		+ "islands=%d %d/%d/%d blind=%s c3=%d rejected=[%s]") % [
		res.map.digest().substr(0, 12), share, rep.lengths, st["segs"], st["chokes"],
		st["cells"], st["cut"], st["detour"], st["c5"], isl[0], isl[1], isl[2], isl[3],
		rep.max_blind, rep.shared_share_pct, ", ".join(rej)]


## LT-188: per side in ChokepointMetric.SIDES order, the side's routes' fields in route order:
## {"len", "segs", "chokes", "cells", "cut", "detour", "blind": Array[int], "c3": int} (c3: the
## side's C3 shared cell share, -1 n/a). `st` = map_stats(res).
static func side_stats(res: MapGenerator.GenResult, st: Dictionary) -> Array:
	var rep := res.report
	var out: Array = []
	for si in ChokepointMetric.SIDES.size():
		var d := {"len": [], "segs": [], "chokes": [], "cells": [], "cut": [], "detour": [],
			"blind": [], "c3": -1}
		for ri in rep.routes.size():
			if rep.sides[ri] != ChokepointMetric.SIDES[si]:
				continue
			(d["len"] as Array).append(rep.lengths[ri])
			for key: String in ["segs", "chokes", "cells", "cut", "detour"]:
				(d[key] as Array).append((st[key] as Array)[ri])
			(d["blind"] as Array).append(rep.max_blind[ri])
		if si < rep.side_shared_share_pct.size():
			d["c3"] = rep.side_shared_share_pct[si]
		out.append(d)
	return out


## LT-188: a two-front map line's body after `seed attempts`: `digest share=.. west: len=[..]
## segs=[..] chokes=[..] cells=[..] cut=[..] detour=[..] blind=[..] c3=.. | east: ... | c5=..
## islands=<n> <min>/<med>/<max> c8=.. rift=.. overlap=..` (c3 per side, -1 n/a; c8: C8 side
## balance %; rift: C9 rift sites; overlap: centre overlap cells).
static func two_front_body(res: MapGenerator.GenResult, share: int, st: Dictionary) -> String:
	var rep := res.report
	var parts := PackedStringArray()
	var sides := side_stats(res, st)
	for si in sides.size():
		var d: Dictionary = sides[si]
		parts.append("%s: len=%s segs=%s chokes=%s cells=%s cut=%s detour=%s blind=%s c3=%d" % [
			ChokepointMetric.SIDE_NAMES[si], d["len"], d["segs"], d["chokes"], d["cells"],
			d["cut"], d["detour"], d["blind"], d["c3"]])
	var isl: Array = st["islands"]
	return "%s share=%d %s | c5=%d islands=%d %d/%d/%d c8=%d rift=%d overlap=%d" % [
		res.map.digest().substr(0, 12), share, " | ".join(parts), st["c5"], isl[0], isl[1],
		isl[2], isl[3], rep.c8_ratio_pct, rep.rift_sites, rep.centre_overlap]


## LT-188: an empty two-front pool: {"west"|"east": {SIDE_ROUTE_KEYS + "c3": []}, "map": {...}}.
static func _side_pool() -> Dictionary:
	var pool := {}
	for side_name in ChokepointMetric.SIDE_NAMES:
		var d := {"c3": []}
		for key in SIDE_ROUTE_KEYS:
			d[key] = []
		pool[side_name] = d
	var per_map := {}
	for key in TWO_FRONT_MAP_KEYS:
		per_map[key] = []
	pool["map"] = per_map
	return pool


## Adds an accepted two-front map's per-side route fields, side C3 and per-map fields to `pool`.
static func _pool_sides(pool: Dictionary, res: MapGenerator.GenResult) -> void:
	var sides := side_stats(res, map_stats(res))
	for si in sides.size():
		var d: Dictionary = sides[si]
		var into: Dictionary = pool[ChokepointMetric.SIDE_NAMES[si]]
		for key in SIDE_ROUTE_KEYS:
			(into[key] as Array).append_array(d[key])
		if int(d["c3"]) >= 0:  # -1 = n/a (one route on the side), left out of the median
			(into["c3"] as Array).append(d["c3"])
	var rep := res.report
	if rep.c8_ratio_pct >= 0:
		(pool["map"]["c8"] as Array).append(rep.c8_ratio_pct)
	(pool["map"]["rift"] as Array).append(rep.rift_sites)
	(pool["map"]["overlap"] as Array).append(rep.centre_overlap)


## The medians of `pool` (_side_pool layout), same layout, each value _median_text's text.
static func side_medians(pool: Dictionary) -> Dictionary:
	var out := {}
	for group: String in pool:
		var d := {}
		for key: String in pool[group]:
			d[key] = _median_text(pool[group][key])
		out[group] = d
	return out


## `west: len .., segs .., ..., c3 .. | east: ... | c8 .., rift .., overlap ..`.
static func side_medians_text(pool: Dictionary) -> String:
	var meds := side_medians(pool)
	var parts := PackedStringArray()
	for side_name in ChokepointMetric.SIDE_NAMES:
		var kv := PackedStringArray()
		for key in Array(SIDE_ROUTE_KEYS) + ["c3"]:
			kv.append("%s %s" % [key, meds[side_name][key]])
		parts.append("%s: %s" % [side_name, ", ".join(kv)])
	var tail := PackedStringArray()
	for key in TWO_FRONT_MAP_KEYS:
		tail.append("%s %s" % [key, meds["map"][key]])
	parts.append(", ".join(tail))
	return " | ".join(parts)


@warning_ignore("integer_division")
static func _median_text(values: Array) -> String:
	if values.is_empty():
		return "n/a"
	var v := values.duplicate()
	v.sort()
	return str(v[v.size() / 2])


## Loads `path` over `base`; [] (after printing why) when it cannot be read or is invalid.
static func load_params(path: String, base: MapGenParams) -> Array:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		printerr("cannot read --params file ", path)
		return []
	var d: Variant = JSON.parse_string(text)
	if not (d is Dictionary):
		printerr("--params file is not a JSON object: ", path)
		return []
	var r := MapGenParams.from_dict(d, base)
	if r["params"] == null:
		printerr("--params errors: ", "; ".join(r["errors"]))
		return []
	return [r["params"]]


static func _opt(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback
